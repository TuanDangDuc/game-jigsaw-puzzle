
import 'dart:async';
import 'dart:math';
import 'dart:typed_data';

import 'package:frontend/network/message_type.dart';
import 'package:frontend/network/packet.dart';
import 'package:frontend/network/socket_service.dart';

class MockSocketService implements SocketService {
  final StreamController<Packet> _controller = StreamController<Packet>.broadcast();
  final Random _random = Random();

  bool _connected = false;
  final String _myPlayerId = 'usr_mock_01';
  String _myNickname = 'player_1';
  final String _botPlayerId = 'usr_bot_02';
  final String _botNickname = 'bot_rival';
  final String _mockMatchId = 'match_mock_01';

  int _gridRows = 4;
  int _gridCols = 4;
  final Set<int> _lockedPieceIds = <int>{};

  Timer? _inviteTimer;
  Timer? _botMoveTimer;

  /// Cấu hình kích thước lưới M x N (vd: 4x4, 5x5) và đặt lại trạng thái mảnh đã khóa.
  void configureMockBoard({required int rows, required int cols}) {
    if (rows <= 0 || cols <= 0) {
      throw ArgumentError('rows and cols must be > 0 (got ${rows}x$cols)');
    }
    _gridRows = rows;
    _gridCols = cols;
    _lockedPieceIds.clear();
  }

  @override
  Stream<Packet> get onPacket => _controller.stream;

  int get _nowUtc => DateTime.now().toUtc().millisecondsSinceEpoch;

  void _emit(Packet packet) {
    if (_connected && !_controller.isClosed) {
      _controller.add(packet);
    }
  }

  @override
  Future<void> connect(String host, int port) async {
    await Future.delayed(const Duration(milliseconds: 100));
    _connected = true;
  }

  @override
  void send(int type, Map<String, dynamic> payload) {
    if (!_connected) return;

    switch (type) {
      case MessageType.loginReq:
        _handleLogin(payload);
        break;
      case MessageType.inviteReq:
        _startMockMatch();
        break;
      case MessageType.inviteReply:
        if (payload['accepted'] == true) {
          _startMockMatch();
        }
        break;
      case MessageType.imageChunkReq:
        final chunkIndex = (payload['chunkIndex'] as int?) ?? 0;
        _emitFakeImageChunk(chunkIndex);
        break;
      case MessageType.pieceMove:
        _handlePieceMove(payload);
        break;
      case MessageType.spectatorJoinReq:
        _handleSpectatorJoin(payload);
        break;
      case MessageType.ping:
        _emit(
          Packet(
            type: MessageType.pong,
            json: {'timestamp': payload['timestamp'], 'serverTime': _nowUtc},
          ),
        );
        break;
    }
  }


  @override
  Future<void> disconnect() async {
    _connected = false;
    _inviteTimer?.cancel();
    _botMoveTimer?.cancel();
  }

  void _handleLogin(Map<String, dynamic> payload) {
    _myNickname = (payload['nickname'] as String?) ?? 'player_1';
    final role = (payload['role'] as String?) ?? 'PLAYER';

    _emit(
      Packet(
        type: MessageType.loginRes,
        json: {
          'success': true,
          'playerId': _myPlayerId,
          'nickname': _myNickname,
          'role': role,
          'serverTime': _nowUtc,
          'message': 'Mock login successful',
        },
      ),
    );

    _emit(
      Packet(
        type: MessageType.playerListSync,
        json: {
          'players': [
            {
              'playerId': _myPlayerId,
              'nickname': _myNickname,
              'status': 'IDLE',
            },
            {
              'playerId': _botPlayerId,
              'nickname': _botNickname,
              'status': 'IDLE',
            },
          ],
          'timestamp': _nowUtc,
        },
      ),
    );

    _emit(
      Packet(
        type: MessageType.matchListSync,
        json: {
          'matches': [
            {
              'matchId': _mockMatchId,
              'player1Nickname': 'alice',
              'player2Nickname': 'bob',
              'player1Locked': 5,
              'player2Locked': 4,
              'totalPieces': 16,
              'spectatorCount': 1,
              'startTime': _nowUtc - 30000,
            },
          ],
          'timestamp': _nowUtc,
        },
      ),
    );

    if (role == 'PLAYER') {
      _inviteTimer?.cancel();
      _inviteTimer = Timer(const Duration(seconds: 2), () {
        _emit(
          Packet(
            type: MessageType.inviteNotify,
            json: {
              'inviteId': 'inv_mock_01',
              'fromPlayerId': _botPlayerId,
              'fromNickname': _botNickname,
              'expiresAt': _nowUtc + 30000,
            },
          ),
        );
      });
    }
  }

  void _handlePieceMove(Map<String, dynamic> payload) {
    if (payload['isDrop'] != true) return;

    final int pieceId = (payload['pieceId'] as int?) ?? -1;
    final int totalPieces = _gridRows * _gridCols;
    if (pieceId < 0 || pieceId >= totalPieces) return;

    final int expectedRow = pieceId ~/ _gridCols;
    final int expectedCol = pieceId % _gridCols;

    int? droppedRow = payload['targetRow'] as int?;
    int? droppedCol = payload['targetCol'] as int?;

    if (droppedRow == null || droppedCol == null) {
      final num? nx = payload['x'] as num?;
      final num? ny = payload['y'] as num?;
      if (nx != null && ny != null) {
        droppedCol = (nx.toDouble() * _gridCols).floor().clamp(0, _gridCols - 1);
        droppedRow = (ny.toDouble() * _gridRows).floor().clamp(0, _gridRows - 1);
      }
    }

    final bool matched = droppedRow == expectedRow && droppedCol == expectedCol;
    if (!matched || _lockedPieceIds.contains(pieceId)) {
      return;
    }

    _lockedPieceIds.add(pieceId);
    final String matchId = (payload['matchId'] as String?) ?? _mockMatchId;

    _emit(
      Packet(
        type: MessageType.pieceLocked,
        json: {
          'matchId': matchId,
          'playerId': _myPlayerId,
          'pieceId': pieceId,
          'targetRow': expectedRow,
          'targetCol': expectedCol,
          'lockedCount': _lockedPieceIds.length,
          'totalPieces': totalPieces,
          'timestamp': _nowUtc,
        },
      ),
    );

    if (_lockedPieceIds.length == totalPieces) {
      _emit(
        Packet(
          type: MessageType.gameOver,
          json: {
            'matchId': matchId,
            'result': 'WIN',
            'winnerId': _myPlayerId,
            'reason': 'COMPLETED',
            'finishedAt': _nowUtc,
          },
        ),
      );
    }
  }

  void _startMockMatch() {
    _lockedPieceIds.clear();
     _emit(
      Packet(
        type: MessageType.roomJoined,
        json: {
          'roomId': 'room_mock_01',
          'matchId': _mockMatchId,
          'players': [
            {'playerId': _myPlayerId, 'nickname': _myNickname},
            {'playerId': _botPlayerId, 'nickname': _botNickname},
          ],
          'createdAt': _nowUtc,
        },
      ),
    );

    _emit(
      Packet(
        type: MessageType.gameStart,
        json: {
          'matchId': _mockMatchId,
          'imageId': 'img_mock_01',
          'gridRows': 4,
          'gridCols': 4,
          'totalPieces': 16,
          'totalBytes': 65536,
          'chunkSize': 32768,
          'totalChunks': 2,
          'imageChecksum': 'mock_sha256_checksum',
          'startTime': _nowUtc,
          'durationMs': 180000,
        },
      ),
    );

    _emitFakeImageChunk(0);
    _emitFakeImageChunk(1);

    _startBotMoves();

  }

  void _handleSpectatorJoin(Map<String, dynamic> payload) {
      final matchId = (payload['matchId'] as String?) ?? _mockMatchId;
    _emit(
      Packet(
        type: MessageType.spectatorJoinRes,
        json: {
          'success': true,
          'matchId': matchId,
          'imageInfo': {
            'imageId': 'img_mock_01',
            'gridRows': 4,
            'gridCols': 4,
            'totalPieces': 16,
            'totalBytes': 65536,
            'chunkSize': 32768,
            'totalChunks': 2,
            'imageChecksum': 'mock_sha256_checksum',
          },
          'boardState': {
            'matchId': matchId,
            'remainingMs': 150000,
            'totalPieces': 16,
            'boards': [
              {
                'playerId': _myPlayerId,
                'nickname': 'alice',
                'connected': true,
                'lockedCount': 2,
                'lockedPieces': [
                  {'pieceId': 0, 'targetRow': 0, 'targetCol': 0},
                  {'pieceId': 1, 'targetRow': 0, 'targetCol': 1},
                ],
              },
              {
                'playerId': _botPlayerId,
                'nickname': 'bob',
                'connected': true,
                'lockedCount': 1,
                'lockedPieces': [
                  {'pieceId': 0, 'targetRow': 0, 'targetCol': 0},
                ],
              },
            ],
            'timestamp': _nowUtc,
          },
        },
      ),
    );

    _emitFakeImageChunk(0);
    _emitFakeImageChunk(1);
    _startBotMoves();
  }

  void _emitFakeImageChunk(int chunkIndex) {
        final fakeRawData = Uint8List.fromList(
      List<int>.filled(1024, chunkIndex + 1),
    );
    final bytes = Uint8List(8 + fakeRawData.length);
    final header = ByteData.sublistView(bytes);
    header.setInt32(0, chunkIndex, Endian.big);
    header.setUint32(4, 0x12345678, Endian.big); 
    bytes.setRange(8, bytes.length, fakeRawData);

    _emit(Packet(type: MessageType.imageChunkData, rawBytes: bytes));
  }

  void _startBotMoves() {
    _botMoveTimer?.cancel();
    _botMoveTimer = Timer.periodic(const Duration(seconds: 2), (_) {
      _emit(
        Packet(
          type: MessageType.pieceMoveBroadcast,
          json: {
            'matchId': _mockMatchId,
            'playerId': _botPlayerId,
            'pieceId': _random.nextInt(16),
            'x': double.parse(_random.nextDouble().toStringAsFixed(3)),
            'y': double.parse(_random.nextDouble().toStringAsFixed(3)),
            'timestamp': _nowUtc,
          },
        ),
      );
    });
  }

  
}
  