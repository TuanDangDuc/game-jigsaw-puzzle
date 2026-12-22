import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:frontend/main.dart';
import 'package:frontend/network/message_type.dart';
import 'package:frontend/network/mock_socket_service.dart';
import 'package:frontend/network/packet.dart';
import 'package:frontend/network/socket_service.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';

class FakeSocketService implements SocketService {
  final StreamController<Packet> _controller = StreamController<Packet>.broadcast();
  final List<({int type, Map<String, dynamic> payload})> sent = [];
  int connectCalls = 0;
  int disconnectCalls = 0;
  Future<void> Function(String host, int port)? onConnect;
  void Function(int type, Map<String, dynamic> payload)? onSend;

  @override
  Stream<Packet> get onPacket => _controller.stream;

  @override
  Future<void> connect(String host, int port) async {
    connectCalls++;
    if (onConnect != null) {
      await onConnect!(host, port);
    }
  }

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
  Future<void> disconnect() async {
    disconnectCalls++;
  }

  void dispose() {
    _controller.close();
  }
}

void main() {
  setUp(() {
    GoogleFonts.config.allowRuntimeFetching = false;
    SharedPreferences.setMockInitialValues({});
  });

  void setDesktopViewport(WidgetTester tester) {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });
  }

  testWidgets('Connect form has no hardcoded IP and validates IP, Port, Nickname', (tester) async {
    setDesktopViewport(tester);
    final socket = FakeSocketService();
    addTearDown(socket.dispose);

    await tester.pumpWidget(JigsawDuelApp(socketService: socket));
    await tester.pump();

    final ipField = tester.widget<TextField>(find.byKey(const Key('input_server_ip')));
    final portField = tester.widget<TextField>(find.byKey(const Key('input_port')));
    final nickField = tester.widget<TextField>(find.byKey(const Key('input_nickname')));
    expect(ipField.controller!.text, isEmpty);
    expect(portField.controller!.text, '9090');
    expect(nickField.controller!.text, isEmpty);

    // Invalid IP
    await tester.enterText(find.byKey(const Key('input_server_ip')), '999.999.1.1');
    await tester.enterText(find.byKey(const Key('input_nickname')), 'valid_user');
    await tester.tap(find.byKey(const Key('btn_connect')));
    await tester.pump();
    expect(find.byKey(const Key('connect_error_banner')), findsOneWidget);
    expect(socket.connectCalls, 0);

    // Invalid Port
    await tester.enterText(find.byKey(const Key('input_server_ip')), 'localhost');
    await tester.enterText(find.byKey(const Key('input_port')), '80');
    await tester.tap(find.byKey(const Key('btn_connect')));
    await tester.pump();
    expect(find.byKey(const Key('connect_error_banner')), findsOneWidget);
    expect(socket.connectCalls, 0);

    // Invalid Nickname
    await tester.enterText(find.byKey(const Key('input_port')), '9090');
    await tester.enterText(find.byKey(const Key('input_nickname')), 'ab!');
    await tester.tap(find.byKey(const Key('btn_connect')));
    await tester.pump();
    expect(find.byKey(const Key('connect_error_banner')), findsOneWidget);
    expect(socket.connectCalls, 0);
  });

  testWidgets('Shows connection refused and NICKNAME_TAKEN errors cleanly', (tester) async {
    setDesktopViewport(tester);
    final socket = FakeSocketService()
      ..onConnect = (_, _) async => throw const SocketException('Connection refused');
    addTearDown(socket.dispose);

    await tester.pumpWidget(JigsawDuelApp(socketService: socket));
    await tester.pump();

    await tester.enterText(find.byKey(const Key('input_server_ip')), '127.0.0.1');
    await tester.enterText(find.byKey(const Key('input_nickname')), 'tuan_01');
    await tester.tap(find.byKey(const Key('btn_connect')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(find.byKey(const Key('connect_error_banner')), findsOneWidget);
    expect(find.byKey(const Key('tab_lobby')), findsNothing);

    // Now socket connects, but server rejects with NICKNAME_TAKEN
    socket.onConnect = null;
    socket.onSend = (type, _) {
      if (type == MessageType.loginReq) {
        socket.emit(MessageType.errorRes, {'code': 'NICKNAME_TAKEN', 'message': 'Taken'});
      }
    };

    await tester.tap(find.byKey(const Key('btn_connect')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(find.byKey(const Key('connect_error_banner')), findsOneWidget);
    expect(find.textContaining('đã có người sử dụng'), findsOneWidget);
    expect(find.byKey(const Key('tab_lobby')), findsNothing);
  });

  testWidgets('MockSocketService login populates Lobby Split View and saves prefs', (tester) async {
    setDesktopViewport(tester);
    final mockSocket = MockSocketService();

    await tester.pumpWidget(JigsawDuelApp(socketService: mockSocket));
    await tester.pump();

    await tester.enterText(find.byKey(const Key('input_server_ip')), '127.0.0.1');
    await tester.enterText(find.byKey(const Key('input_port')), '9090');
    await tester.enterText(find.byKey(const Key('input_nickname')), 'newbie_mt');
    await tester.tap(find.byKey(const Key('btn_connect')));
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pumpAndSettle();

    // Entered Lobby Split View with MockSocketService data
    expect(find.byKey(const Key('tab_lobby')), findsOneWidget);
    expect(find.text('newbie_mt (Bạn)'), findsOneWidget);
    expect(find.text('bot_rival'), findsOneWidget);
    expect(find.text('alice'), findsNWidgets(2));
    expect(find.text('bob'), findsNWidgets(2));

    // Verify SharedPreferences saved host/port/nickname
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('last_server_ip'), '127.0.0.1');
    expect(prefs.getString('last_server_port'), '9090');
    expect(prefs.getString('last_nickname'), 'newbie_mt');

    // Cleanly disconnect so MockSocketService's 2s timer cancels before test end
    await tester.tap(find.byKey(const Key('btn_disconnect')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pump();
    expect(find.byKey(const Key('btn_connect')), findsOneWidget);
  });

  testWidgets('Zero fake data when silent, realtime status badges, tab switch keeps connection, and VI/EN toggle', (tester) async {
    setDesktopViewport(tester);
    final socket = FakeSocketService();
    socket.onSend = (type, payload) {
      if (type == MessageType.loginReq) {
        socket.emit(MessageType.loginRes, {
          'success': true,
          'playerId': 'u_self',
          'nickname': payload['nickname'],
          'role': 'PLAYER',
          'serverTime': 1765632000000,
        });
      }
    };
    addTearDown(socket.dispose);

    await tester.pumpWidget(JigsawDuelApp(socketService: socket));
    await tester.pump();

    await tester.enterText(find.byKey(const Key('input_server_ip')), 'localhost');
    await tester.enterText(find.byKey(const Key('input_nickname')), 'me_user');
    await tester.tap(find.byKey(const Key('btn_connect')));
    await tester.pumpAndSettle();

    // No sync packets received yet -> must show empty states (ZERO fake data!)
    expect(find.text('Chưa có người chơi nào trực tuyến.'), findsOneWidget);
    expect(find.text('Hiện chưa có trận đấu nào đang diễn ra.'), findsOneWidget);

    // Emit realtime PLAYER_LIST_SYNC with all 3 statuses
    socket.emit(MessageType.playerListSync, {
      'players': [
        {'playerId': 'u_self', 'nickname': 'me_user', 'status': 'IDLE'},
        {'playerId': 'u_idle', 'nickname': 'idle_friend', 'status': 'IDLE'},
        {'playerId': 'u_inv', 'nickname': 'busy_friend', 'status': 'INVITING'},
        {'playerId': 'u_match', 'nickname': 'gaming_friend', 'status': 'IN_MATCH'},
      ],
      'timestamp': 1765632010000,
    });
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(find.text('Rảnh (IDLE)'), findsNWidgets(2));
    expect(find.text('Đang mời'), findsOneWidget);
    expect(find.text('Đang đấu'), findsOneWidget);

    // Invite button enabled ONLY for u_idle, disabled for self, u_inv, u_match
    InkWell buttonInkWell(String keyName) => tester.widget<InkWell>(
          find.descendant(of: find.byKey(Key(keyName)), matching: find.byType(InkWell)),
        );
    expect(buttonInkWell('invite_btn_u_idle').onTap, isNotNull);
    expect(buttonInkWell('invite_btn_u_self').onTap, isNull);
    expect(buttonInkWell('invite_btn_u_inv').onTap, isNull);
    expect(buttonInkWell('invite_btn_u_match').onTap, isNull);

    // Switch to Match History tab -> placeholder only, zero fake rows, socket stays connected
    await tester.tap(find.byKey(const Key('tab_history')));
    await tester.pump();
    expect(find.textContaining('Placeholder UI'), findsOneWidget);
    expect(socket.disconnectCalls, 0);

    // Toggle VI -> EN
    await tester.tap(find.byKey(const Key('btn_lang_shell')));
    await tester.pump();
    expect(find.text('Match History'), findsAtLeastNWidgets(1));
    expect(find.text('Disconnect'), findsOneWidget);

    // Switch back to Lobby -> state preserved
    await tester.tap(find.byKey(const Key('tab_lobby')));
    await tester.pump();
    expect(find.text('idle_friend'), findsOneWidget);
    expect(socket.disconnectCalls, 0);
  });
}
