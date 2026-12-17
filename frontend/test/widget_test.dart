import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:frontend/main.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() {
    GoogleFonts.config.allowRuntimeFetching = false;
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets('JigsawDuelApp renders ConnectScreen smoke test', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    await tester.pumpWidget(const JigsawDuelApp());
    await tester.pump();

    expect(find.text('Jigsaw Duel'), findsOneWidget);
    expect(find.byKey(const Key('input_server_ip')), findsOneWidget);
    expect(find.byKey(const Key('input_port')), findsOneWidget);
    expect(find.byKey(const Key('input_nickname')), findsOneWidget);
    expect(find.byKey(const Key('btn_connect')), findsOneWidget);
  });
}
