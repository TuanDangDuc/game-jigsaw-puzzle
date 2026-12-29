import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:frontend/lobby/lobby_controller.dart';
import 'package:frontend/main.dart';
import 'package:frontend/network/message_type.dart';
import 'package:frontend/network/packet.dart';
import 'package:frontend/network/socket_service.dart';
import 'package:frontend/network/tcp_socket_service.dart';
import 'package:frontend/ui/app_strings.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeSocketService implements SocketService {
  final StreamController<Packet> _controller = StreamController<Packet>.broadcast();
  final List<({int type, Map<String, dynamic> payload})> sent = [];
  void Function(int type, Map<String, dynamic> payload)? onSend;

  @override
  Stream<Packet> get onPacket => _controller.stream;

  @override
  Future<void> connect(String host, int port) async {}

  @override
  void send(int type, Map<String, dynamic> payload) {
    sent.add((type: type, payload: payload));
    onSend?.call(type, payload);
  }

  void emit(int type, Map<String, dynamic> json) {
    if (!_controller.isClosed) {
      _controller.add(Packet(type: type, json: json));
    }
  }

  @override
  Future<void> disconnect() async {}

  void dispose() {
    _controller.close();
  }
}

class _LoopbackServer {
  final ServerSocket server;
  final Map<String, Socket> socketsByPlayerId = {};
  final Map<String, String> nicknamesByPlayerId = {};
  final Map<String, _PendingInvite> invitesById = {};
  int _nextId = 1;

  _LoopbackServer._(this.server) {
    server.listen(_handleClient);
  }

  static Future<_LoopbackServer> start() async {
    final server = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    return _LoopbackServer._(server);
  }

  int get port => server.port;

  void _handleClient(Socket socket) {
    final buffer = BytesBuilder(copy: false);
    String? playerId;

    socket.listen(
      (chunk) {
        buffer.add(chunk);
        final data = buffer.takeBytes();
        var offset = 0;
        while (data.length - offset >= 4) {
          final header = ByteData.sublistView(data, offset, offset + 4);
          final length = header.getInt32(0, Endian.big);
          if (data.length - offset < 4 + length) break;
          final type = data[offset + 4];
          final payloadBytes = Uint8List.sublistView(data, offset + 5, offset + 4 + length);
          offset += 4 + length;
          final json = jsonDecode(utf8.decode(payloadBytes)) as Map<String, dynamic>;
          playerId = _dispatch(socket, playerId, type, json);
        }
        if (offset < data.length) {
          buffer.add(Uint8List.sublistView(data, offset));
        }
      },
      onError: (_) {},
      onDone: () {
        if (playerId != null) {
          socketsByPlayerId.remove(playerId);
          nicknamesByPlayerId.remove(playerId);
        }
      },
    );
  }

  String? _dispatch(Socket socket, String? playerId, int type, Map<String, dynamic> json) {
    final now = DateTime.now().toUtc().millisecondsSinceEpoch;
    switch (type) {
      case MessageType.loginReq:
        final id = 'usr_${_nextId++}';
        final nick = json['nickname'] as String;
        socketsByPlayerId[id] = socket;
        nicknamesByPlayerId[id] = nick;
        _sendFrame(socket, MessageType.loginRes, {
          'success': true,
          'playerId': id,
          'nickname': nick,
          'role': 'PLAYER',
          'serverTime': now,
        });
        _broadcastPlayers();
        return id;

      case MessageType.inviteReq:
        final targetId = json['targetPlayerId'] as String;
        final targetSocket = socketsByPlayerId[targetId];
        if (playerId == null || targetSocket == null) return playerId;
        final inviteId = 'inv_${_nextId++}';
        final expiresAt = now + 30000;
        invitesById[inviteId] = _PendingInvite(inviteId, playerId, targetId);
        _sendFrame(targetSocket, MessageType.inviteNotify, {
          'inviteId': inviteId,
          'fromPlayerId': playerId,
          'fromNickname': nicknamesByPlayerId[playerId] ?? '',
          'expiresAt': expiresAt,
        });
        return playerId;

      case MessageType.inviteCancelReq:
        final targetId = json['targetPlayerId'] as String?;
        final entry = invitesById.values.where((i) => i.fromId == playerId && i.targetId == targetId).firstOrNull;
        if (entry != null) {
          invitesById.remove(entry.inviteId);
          final payload = {
            'inviteId': entry.inviteId,
            'fromPlayerId': entry.fromId,
            'targetPlayerId': entry.targetId,
            'reason': 'CANCELLED',
            'timestamp': now,
          };
          final fromSock = socketsByPlayerId[entry.fromId];
          final toSock = socketsByPlayerId[entry.targetId];
          if (fromSock != null) _sendFrame(fromSock, MessageType.inviteCancelled, payload);
          if (toSock != null) _sendFrame(toSock, MessageType.inviteCancelled, payload);
        }
        return playerId;

      case MessageType.inviteReply:
        final inviteId = json['inviteId'] as String;
        final accepted = json['accepted'] == true;
        final entry = invitesById.remove(inviteId);
        if (entry == null) return playerId;
        final fromSock = socketsByPlayerId[entry.fromId];
        final toSock = socketsByPlayerId[entry.targetId];
        if (!accepted) {
          if (fromSock != null) {
            _sendFrame(fromSock, MessageType.inviteCancelled, {
              'inviteId': entry.inviteId,
              'fromPlayerId': entry.fromId,
              'targetPlayerId': entry.targetId,
              'reason': 'DECLINED',
              'timestamp': now,
            });
          }
        } else {
          final roomPayload = {
            'roomId': 'room_tcp_01',
            'matchId': 'match_tcp_01',
            'players': [
              {'playerId': entry.fromId, 'nickname': nicknamesByPlayerId[entry.fromId] ?? ''},
              {'playerId': entry.targetId, 'nickname': nicknamesByPlayerId[entry.targetId] ?? ''},
            ],
            'createdAt': now,
          };
          if (fromSock != null) _sendFrame(fromSock, MessageType.roomJoined, roomPayload);
          if (toSock != null) _sendFrame(toSock, MessageType.roomJoined, roomPayload);
        }
        return playerId;
    }
    return playerId;
  }

  void _broadcastPlayers() {
    final payload = {
      'players': nicknamesByPlayerId.entries
          .map((e) => {'playerId': e.key, 'nickname': e.value, 'status': 'IDLE'})
          .toList(),
      'timestamp': DateTime.now().toUtc().millisecondsSinceEpoch,
    };
    for (final s in socketsByPlayerId.values) {
      _sendFrame(s, MessageType.playerListSync, payload);
    }
  }

  void _sendFrame(Socket socket, int type, Map<String, dynamic> json) {
    final bytes = utf8.encode(jsonEncode(json));
    final length = 1 + bytes.length;
    final frame = Uint8List(4 + length);
    ByteData.sublistView(frame)
      ..setInt32(0, length, Endian.big)
      ..setUint8(4, type);
    frame.setRange(5, frame.length, bytes);
    socket.add(frame);
  }

  Future<void> close() async {
    for (final s in socketsByPlayerId.values.toList()) {
      s.destroy();
    }
    socketsByPlayerId.clear();
    await server.close();
  }
}

class _PendingInvite {
  final String inviteId;
  final String fromId;
  final String targetId;
  _PendingInvite(this.inviteId, this.fromId, this.targetId);
}

void main() {
  setUp(() {
    GoogleFonts.config.allowRuntimeFetching = false;
    SharedPreferences.setMockInitialValues({});
  });

  Future<_FakeSocketService> loginToLobby(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    final socket = _FakeSocketService();
    addTearDown(socket.dispose);
    socket.onSend = (type, payload) {
      if (type == MessageType.loginReq) {
        socket.emit(MessageType.loginRes, {
          'success': true,
          'playerId': 'u_me',
          'nickname': payload['nickname'],
          'role': 'PLAYER',
          'serverTime': DateTime.now().toUtc().millisecondsSinceEpoch,
        });
        socket.emit(MessageType.playerListSync, {
          'players': [
            {'playerId': 'u_me', 'nickname': payload['nickname'], 'status': 'IDLE'},
            {'playerId': 'u_rival', 'nickname': 'rival_01', 'status': 'IDLE'},
          ],
          'timestamp': DateTime.now().toUtc().millisecondsSinceEpoch,
        });
      }
    };

    await tester.pumpWidget(JigsawDuelApp(socketService: socket));
    await tester.pump();
    await tester.enterText(find.byKey(const Key('input_server_ip')), '127.0.0.1');
    await tester.enterText(find.byKey(const Key('input_nickname')), 'me_player');
    await tester.tap(find.byKey(const Key('btn_connect')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    await tester.pump();
    return socket;
  }

  testWidgets('Outgoing invite -> cancel closes modal and shows notice', (tester) async {
    final socket = await loginToLobby(tester);

    await tester.tap(find.byKey(const Key('invite_btn_u_rival')));
    await tester.pump();

    expect(find.byKey(const Key('modal_outgoing_invite')), findsOneWidget);
    expect(socket.sent.last.type, MessageType.inviteReq);
    expect(socket.sent.last.payload['targetPlayerId'], 'u_rival');

    await tester.tap(find.byKey(const Key('btn_cancel_invite')));
    await tester.pump();
    expect(socket.sent.last.type, MessageType.inviteCancelReq);
    expect(socket.sent.last.payload['targetPlayerId'], 'u_rival');

    socket.emit(MessageType.inviteCancelled, {
      'inviteId': 'inv_1',
      'fromPlayerId': 'u_me',
      'targetPlayerId': 'u_rival',
      'reason': 'CANCELLED',
      'timestamp': DateTime.now().toUtc().millisecondsSinceEpoch,
    });
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(find.byKey(const Key('modal_outgoing_invite')), findsNothing);
    expect(find.textContaining('đã hủy lời mời'), findsOneWidget);
  });

  testWidgets('Outgoing invite -> declined and TARGET_BUSY error show friendly notices', (tester) async {
    final socket = await loginToLobby(tester);

    // Declined
    await tester.tap(find.byKey(const Key('invite_btn_u_rival')));
    await tester.pump();
    socket.emit(MessageType.inviteCancelled, {
      'inviteId': 'inv_2',
      'fromPlayerId': 'u_me',
      'targetPlayerId': 'u_rival',
      'reason': 'DECLINED',
      'timestamp': DateTime.now().toUtc().millisecondsSinceEpoch,
    });
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.byKey(const Key('modal_outgoing_invite')), findsNothing);
    expect(find.textContaining('từ chối'), findsOneWidget);

    // TARGET_BUSY error closes modal and shows friendly notice
    await tester.tap(find.byKey(const Key('invite_btn_u_rival')));
    await tester.pump();
    expect(find.byKey(const Key('modal_outgoing_invite')), findsOneWidget);
    socket.emit(MessageType.errorRes, {
      'code': 'TARGET_BUSY',
      'message': 'Busy',
      'refMessageType': MessageType.inviteReq,
      'timestamp': DateTime.now().toUtc().millisecondsSinceEpoch,
    });
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.byKey(const Key('modal_outgoing_invite')), findsNothing);
    expect(find.textContaining('đang bận'), findsOneWidget);
  });

  testWidgets('Incoming invite -> decline closes locally; cancelled/expired auto-close', (tester) async {
    final socket = await loginToLobby(tester);
    final expiresAt = DateTime.now().toUtc().millisecondsSinceEpoch + 30000;

    // Decline locally
    socket.emit(MessageType.inviteNotify, {
      'inviteId': 'inv_in_1',
      'fromPlayerId': 'u_rival',
      'fromNickname': 'rival_01',
      'expiresAt': expiresAt,
    });
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.byKey(const Key('modal_incoming_invite')), findsOneWidget);

    await tester.tap(find.byKey(const Key('btn_decline_invite')));
    await tester.pump();
    expect(socket.sent.last.type, MessageType.inviteReply);
    expect(socket.sent.last.payload, {'inviteId': 'inv_in_1', 'accepted': false});
    expect(find.byKey(const Key('modal_incoming_invite')), findsNothing);

    // Challenger cancels -> popup auto-closes
    socket.emit(MessageType.inviteNotify, {
      'inviteId': 'inv_in_2',
      'fromPlayerId': 'u_rival',
      'fromNickname': 'rival_01',
      'expiresAt': expiresAt,
    });
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.byKey(const Key('modal_incoming_invite')), findsOneWidget);

    socket.emit(MessageType.inviteCancelled, {
      'inviteId': 'inv_in_2',
      'fromPlayerId': 'u_rival',
      'targetPlayerId': 'u_me',
      'reason': 'CANCELLED',
      'timestamp': DateTime.now().toUtc().millisecondsSinceEpoch,
    });
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.byKey(const Key('modal_incoming_invite')), findsNothing);
    expect(find.textContaining('Đối thủ đã hủy'), findsOneWidget);
  });

  testWidgets('Accept invite -> ROOM_JOINED navigates to MatchPrepScreen', (tester) async {
    final socket = await loginToLobby(tester);
    final expiresAt = DateTime.now().toUtc().millisecondsSinceEpoch + 30000;

    socket.emit(MessageType.inviteNotify, {
      'inviteId': 'inv_join',
      'fromPlayerId': 'u_rival',
      'fromNickname': 'rival_01',
      'expiresAt': expiresAt,
    });
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    await tester.tap(find.byKey(const Key('btn_accept_invite')));
    await tester.pump();
    expect(socket.sent.last.type, MessageType.inviteReply);
    expect(socket.sent.last.payload, {'inviteId': 'inv_join', 'accepted': true});

    socket.emit(MessageType.roomJoined, {
      'roomId': 'room_99',
      'matchId': 'match_99',
      'players': [
        {'playerId': 'u_rival', 'nickname': 'rival_01'},
        {'playerId': 'u_me', 'nickname': 'me_player'},
      ],
      'createdAt': DateTime.now().toUtc().millisecondsSinceEpoch,
    });
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(find.byKey(const Key('modal_incoming_invite')), findsNothing);
    expect(find.byKey(const Key('match_prep_card')), findsOneWidget);
    expect(find.textContaining('room_99'), findsOneWidget);
    expect(find.textContaining('match_99'), findsOneWidget);
    expect(find.text('rival_01'), findsOneWidget);
    expect(find.text('me_player (Bạn)'), findsOneWidget);
  });

  test('Real TcpSocketService end-to-end: Cancel, Decline, and Accept -> ROOM_JOINED', () async {
    final server = await _LoopbackServer.start();
    final a = LobbyController(socketService: TcpSocketService());
    final b = LobbyController(socketService: TcpSocketService());

    Future<void> waitUntil(bool Function() condition) async {
      final deadline = DateTime.now().add(const Duration(seconds: 3));
      while (!condition()) {
        if (DateTime.now().isAfter(deadline)) {
          throw TimeoutException('Condition not met in time');
        }
        await Future<void>.delayed(const Duration(milliseconds: 15));
      }
    }

    try {
      expect(await a.connectAndLogin(host: '127.0.0.1', port: server.port, nickname: 'tcp_a', lang: AppLang.vi), isTrue);
      expect(await b.connectAndLogin(host: '127.0.0.1', port: server.port, nickname: 'tcp_b', lang: AppLang.vi), isTrue);
      await waitUntil(() => a.players.any((p) => p.nickname == 'tcp_b'));
      final bEntry = a.players.firstWhere((p) => p.nickname == 'tcp_b');

      // 1) Invite -> Cancel
      a.sendInvite(bEntry, AppLang.vi);
      await waitUntil(() => b.incomingInvite != null);
      a.cancelOutgoingInvite(AppLang.vi);
      await waitUntil(() => a.outgoingInvite == null && b.incomingInvite == null);

      // 2) Invite -> Decline
      a.sendInvite(bEntry, AppLang.vi);
      await waitUntil(() => b.incomingInvite != null);
      b.replyToIncomingInvite(false, AppLang.vi);
      await waitUntil(() => a.outgoingInvite == null && b.incomingInvite == null);

      // 3) Invite -> Accept -> ROOM_JOINED
      a.sendInvite(bEntry, AppLang.vi);
      await waitUntil(() => b.incomingInvite != null);
      b.replyToIncomingInvite(true, AppLang.vi);
      await waitUntil(() => a.activeRoom != null && b.activeRoom != null);

      expect(a.activeRoom!.roomId, 'room_tcp_01');
      expect(b.activeRoom!.roomId, 'room_tcp_01');
      expect(a.activeRoom!.matchId, 'match_tcp_01');
      expect(b.activeRoom!.matchId, 'match_tcp_01');
    } finally {
      await a.disconnect();
      await b.disconnect();
      a.dispose();
      b.dispose();
      await server.close();
    }
  });
}
