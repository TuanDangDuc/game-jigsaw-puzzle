import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/foundation.dart';
import 'package:frontend/network/message_type.dart';
import 'package:frontend/network/packet.dart';
import 'package:frontend/network/socket_service.dart';

class TcpSocketService implements SocketService {
  static const int defaultMaxFrameSize = 5 * 1024 * 1024;
  static const Duration defaultHeartbeatInterval = Duration(seconds: 5);
  static const int maxMissedPongs = 3;

  final int maxFrameSize;
  final Duration heartbeatInterval;
  final StreamController<Packet> _controller =
      StreamController<Packet>.broadcast();
  final BytesBuilder _buffer = BytesBuilder(copy: false);

  Socket? _socket;
  StreamSubscription<Uint8List>? _socketSub;

  Timer? _heartbeatTimer;
  int? _lastRttMs;
  int _missedPongs = 0;
  final Map<int, Stopwatch> _pendingPings = {};
  int _pingSeq = 0;

  int? get lastRttMs => _lastRttMs;

  TcpSocketService({
    this.maxFrameSize = defaultMaxFrameSize,
    this.heartbeatInterval = defaultHeartbeatInterval,
  });

  @override
  Stream<Packet> get onPacket => _controller.stream;

  @override
  Future<void> connect(String host, int port) async {
    await disconnect();
    _buffer.clear();

    final socket = await Socket.connect(host, port);
    _socket = socket;

    _socketSub = socket.listen(
      _onRawData,
      onError: (Object error, StackTrace stack) {
        if (!_controller.isClosed) {
          _controller.addError(error, stack);
        }
        unawaited(disconnect());
      },
      onDone: () {
        if (!_controller.isClosed) {
          _controller.addError(
            const SocketException("Server closed connection"),
          );
        }
        unawaited(disconnect());
      },
      cancelOnError: true,
    );

    _startHeartbeat();
  }

  @override
  Future<void> disconnect() async {
    _stopHeartbeat();
    _lastRttMs = null;

    final sub = _socketSub;
    _socketSub = null;
    if (sub != null) {
      await sub.cancel();
    }

    final socket = _socket;
    _socket = null;
    if (socket != null) {
      try {
        socket.destroy();
      } catch (_) {}
    }
    _buffer.clear();
  }

  @override
  void send(int type, Map<String, dynamic> payload) {
    final socket = _socket;
    if (socket == null) {
      throw StateError('Socket is not connected');
    }

    final payloadBytes = utf8.encode(jsonEncode(payload));
    final length = 1 + payloadBytes.length;

    if (length > maxFrameSize) {
      throw ArgumentError('Outbound frame too large: $length');
    }

    final frame = Uint8List(4 + length);
    final header = ByteData.sublistView(frame);
    header.setInt32(0, length, Endian.big);
    header.setUint8(4, type);
    frame.setRange(5, frame.length, payloadBytes);

    socket.add(frame);
  }

  void _onRawData(Uint8List chunk) {
    _buffer.add(chunk);
    if (_buffer.length < 4) return;

    final data = _buffer.takeBytes();
    int offset = 0;

    while (data.length - offset >= 4) {
      final header = ByteData.sublistView(data, offset, offset + 4);
      final length = header.getInt32(0, Endian.big);
      if (length < 1 || length > maxFrameSize) {
        if (!_controller.isClosed) {
          _controller.addError(
            FormatException('Invalid frame length: $length'),
          );
        }
        unawaited(disconnect());
        return;
      }

      if (data.length - offset < 4 + length) {
        break;
      }

      final type = data[offset + 4];
      final payloadView = Uint8List.sublistView(data, offset + 5, offset + 4 + length);
      offset += 4 + length;

      _dispatchDecodedFrame(type, payloadView);
    }

    if (offset < data.length) {
      _buffer.add(Uint8List.sublistView(data, offset));
    }
  }

  void _dispatchDecodedFrame(int type, Uint8List payloadView) {
    if (_controller.isClosed) return;

    if (type == MessageType.imageChunkData) {
      _controller.add(Packet(
        type: type,
        rawBytes: Uint8List.fromList(payloadView),
        ));
      return;
    }
    
    try {
      final decoded = payloadView.isEmpty 
        ? <String, dynamic>{} 
        : jsonDecode(utf8.decode(payloadView)) as Map<String, dynamic>;
      if (type == MessageType.pong) {
        _onPongReceived(decoded);
      }
      _controller.add(Packet(type: type, json: decoded));
    } catch (err, stack) {
      _controller.addError(FormatException('Malformed JSON payload: $err'), stack);
    }
  }

  void _startHeartbeat() {
    _stopHeartbeat();
    _missedPongs = 0;

    _heartbeatTimer = Timer.periodic(heartbeatInterval, (_) {
      if (_socket == null) {
        _stopHeartbeat();
        return;
      }

      if (_missedPongs >= maxMissedPongs) {
        _handleConnectionLost('Heartbeat timeout (missed $_missedPongs pongs)');
        return;
      }

      final seq = ++_pingSeq;
      _pendingPings[seq] = Stopwatch()..start();
      _missedPongs++;

      try {
        send(MessageType.ping, {
          'seq': seq,
          'timestamp': DateTime.now().toUtc().millisecondsSinceEpoch,
        });
      } catch (e) {
        _handleConnectionLost('Fail to send ping: $e');
      } 
    });
  }

  void _stopHeartbeat() {
    _heartbeatTimer?.cancel();
    _heartbeatTimer = null;
    _pendingPings.clear();
    _missedPongs = 0;
  }

  void _handleConnectionLost(String reason) {
    _stopHeartbeat();
    if (!_controller.isClosed) {
      _controller.addError(SocketException(reason));
    }
    unawaited(disconnect());
  }

  void _onPongReceived(Map<String, dynamic> payload) {
    _missedPongs = 0;
    final seq = (payload['seq'] as num?)?.toInt();
    if (seq != null) {
      final sw = _pendingPings.remove(seq);
      if (sw != null) {
        sw.stop();
        _lastRttMs = sw.elapsedMilliseconds;
        return;
      }
    }

    final sentTs = (payload['timestamp'] as num?)?.toInt();
    if (sentTs != null) {
      _lastRttMs = DateTime.now().toUtc().millisecondsSinceEpoch - sentTs;
    }
    debugPrint('PONG seq=$seq rtt=${_lastRttMs}ms');
  }
}
