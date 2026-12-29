import 'dart:async';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:frontend/network/message_type.dart';
import 'package:frontend/network/mock_socket_service.dart';
import 'package:frontend/network/packet.dart';
import 'package:frontend/network/socket_service.dart';
import 'package:frontend/puzzle/controller/puzzle_board_controller.dart';
import 'package:frontend/puzzle/layout/puzzle_board_layout.dart';
import 'package:frontend/puzzle/models/puzzle_init_data.dart';
import 'package:frontend/puzzle/models/puzzle_piece_state.dart';
import 'package:frontend/puzzle/services/image_slicer.dart';
import 'package:frontend/puzzle/widgets/puzzle_canvas_widget.dart';
import 'package:google_fonts/google_fonts.dart';

class _SpySocketService implements SocketService {
  final StreamController<Packet> _controller = StreamController<Packet>.broadcast();
  final List<({int type, Map<String, dynamic> payload})> sentPackets = [];

  @override
  Stream<Packet> get onPacket => _controller.stream;

  @override
  Future<void> connect(String host, int port) async {}

  @override
  Future<void> disconnect() async => _controller.close();

  @override
  void send(int type, Map<String, dynamic> payload) {
    sentPackets.add((type: type, payload: Map<String, dynamic>.from(payload)));
  }

  void emitFromServer(Packet packet) => _controller.add(packet);
}

Future<Uint8List> _createQuadrantPngBytes(int size) async {
  final ui.PictureRecorder recorder = ui.PictureRecorder();
  final ui.Canvas canvas = ui.Canvas(
    recorder,
    ui.Rect.fromLTWH(0, 0, size.toDouble(), size.toDouble()),
  );
  final double half = size / 2;
  canvas.drawRect(ui.Rect.fromLTWH(0, 0, half, half), ui.Paint()..color = const Color(0xFFEF4444));
  canvas.drawRect(ui.Rect.fromLTWH(half, 0, half, half), ui.Paint()..color = const Color(0xFF22C55E));
  canvas.drawRect(ui.Rect.fromLTWH(0, half, half, half), ui.Paint()..color = const Color(0xFF3B82F6));
  canvas.drawRect(ui.Rect.fromLTWH(half, half, half, half), ui.Paint()..color = const Color(0xFFF59E0B));

  final ui.Picture picture = recorder.endRecording();
  final ui.Image image = await picture.toImage(size, size);
  final ByteData? byteData = await image.toByteData(format: ui.ImageByteFormat.png);
  picture.dispose();
  image.dispose();
  return byteData!.buffer.asUint8List();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  group('AC1: Client-Side ImageSlicer (4x4 & 5x5)', () {
    test('slices synthetic 400x400 image into exact 4x4 (16) and 5x5 (25) square pieces', () async {
      final Uint8List bytes = await _createQuadrantPngBytes(400);

      for (final int grid in const <int>[4, 5]) {
        final SlicedPuzzleImages sliced = await ImageSlicer.slice(
          imageBytes: bytes,
          rows: grid,
          cols: grid,
        );

        expect(sliced.piecesById.length, grid * grid);
        for (int pieceId = 0; pieceId < grid * grid; pieceId++) {
          final ui.Image pieceImg = sliced.piecesById[pieceId]!;
          expect(pieceImg.width, 400 ~/ grid);
          expect(pieceImg.height, 400 ~/ grid);
          expect(pieceImg.width, pieceImg.height);
        }

        // Mảnh góc trên-trái (0) và góc dưới-phải (cuối) có màu sắc khác nhau -> cắt đúng vùng ảnh
        final ByteData topLeftPx = (await sliced.piecesById[0]!.toByteData())!;
        final ByteData bottomRightPx = (await sliced.piecesById[grid * grid - 1]!.toByteData())!;
        expect(topLeftPx.getUint32(0), isNot(equals(bottomRightPx.getUint32(0))));

        sliced.dispose();
      }
    });

    test('slices bundled sample asset img_landscape_01.jpg for both 4x4 and 5x5 without distortion', () async {
      final File assetFile = File('assets/puzzles/img_landscape_01.jpg');
      expect(assetFile.existsSync(), isTrue);
      final Uint8List bytes = await assetFile.readAsBytes();

      for (final int grid in const <int>[4, 5]) {
        final SlicedPuzzleImages sliced = await ImageSlicer.slice(
          imageBytes: bytes,
          rows: grid,
          cols: grid,
        );

        expect(sliced.sourceImage.width, sliced.sourceImage.height);
        expect(sliced.piecesById.length, grid * grid);
        for (final ui.Image pieceImg in sliced.piecesById.values) {
          expect(pieceImg.width, pieceImg.height);
          expect(pieceImg.width, (sliced.sourceImage.width / grid).round());
        }
        sliced.dispose();
      }
    });
  });

  group('AC2, AC3, AC4: Controller Z-index, PIECE_MOVE payload, Locking & Return Animation', () {
    test('raises z-index on pan start, emits {pieceId, targetRow, targetCol}, locks piece, and prevents re-dragging', () async {
      final Uint8List bytes = await _createQuadrantPngBytes(400);
      final _SpySocketService spySocket = _SpySocketService();
      final List<int> returnedPieces = <int>[];

      final PuzzleInitData initData = PuzzleInitData(
        roomId: 'room_test_01',
        matchId: 'match_test_01',
        imageId: 'img_test',
        gridRows: 4,
        gridCols: 4,
        shuffledPieceIds: List<int>.generate(16, (int i) => 15 - i),
        imageBytes: bytes,
      );

      final PuzzleBoardController controller = PuzzleBoardController(
        initData: initData,
        socketService: spySocket,
        enableSystemSounds: false,
        dropRejectTimeout: const Duration(milliseconds: 50),
        onAnimateReturn: (PuzzlePieceState piece, ui.Offset from, ui.Offset to) {
          returnedPieces.add(piece.pieceId);
          piece.center = to;
        },
      );
      await controller.initialize();

      final PuzzleBoardLayout layout = PuzzleBoardLayout.compute(
        canvasSize: const ui.Size(1280, 720),
        rows: 4,
        cols: 4,
      );
      controller.updateLayout(layout);

      // Mảnh đầu danh sách (z-index thấp nhất) là pieceId = 15
      final PuzzlePieceState piece5 = controller.pieces.firstWhere((PuzzlePieceState p) => p.pieceId == 5);
      final ui.Offset grabPos = piece5.center + const ui.Offset(5, -4);

      // AC2: Nhấn giữ nâng mảnh lên z-index cao nhất và giữ offset không giật nhảy
      controller.handlePanStart(grabPos);
      expect(controller.draggingPieceId, 5);
      expect(controller.pieces.last.pieceId, 5);

      // Kéo tới ô (1, 1) (tâm mảnh rơi đúng tâm ô (1, 1))
      final ui.Offset cell11Center = layout.cellCenter(1, 1);
      controller.handlePanUpdate(cell11Center + const ui.Offset(5, -4));
      expect(controller.hoverCell, const GridCell(1, 1));
      controller.handlePanEnd();

      // AC4: Kiểm tra payload JSON phát ra chứa đủ {roomId, pieceId, targetRow, targetCol} + 0x0C fields
      expect(spySocket.sentPackets.length, 1);
      final sent = spySocket.sentPackets.single;
      expect(sent.type, MessageType.pieceMove);
      expect(sent.payload['roomId'], 'room_test_01');
      expect(sent.payload['matchId'], 'match_test_01');
      expect(sent.payload['pieceId'], 5);
      expect(sent.payload['targetRow'], 1);
      expect(sent.payload['targetCol'], 1);
      expect(sent.payload['isDrop'], isTrue);
      expect(sent.payload['x'], closeTo(0.375, 1e-6));
      expect(sent.payload['y'], closeTo(0.375, 1e-6));

      // Giả lập Server gửi 0x0E PIECE_LOCKED
      spySocket.emitFromServer(
        const Packet(
          type: MessageType.pieceLocked,
          json: <String, dynamic>{
            'matchId': 'match_test_01',
            'pieceId': 5,
            'targetRow': 1,
            'targetCol': 1,
            'lockedCount': 1,
            'totalPieces': 16,
          },
        ),
      );
      await Future<void>.delayed(Duration.zero);

      // AC3: Mảnh được snap đúng tâm ô, isLocked = true và không thể kéo lại
      expect(piece5.isLocked, isTrue);
      expect(piece5.center, cell11Center);
      expect(controller.lockedCount, 1);

      controller.handlePanStart(cell11Center);
      expect(controller.draggingPieceId, isNull);

      // Thử kéo mảnh 0 rồi bấm cancel (mất focus) -> trả về khay, không dính mảnh
      final PuzzlePieceState piece0 = controller.pieces.firstWhere((PuzzlePieceState p) => p.pieceId == 0);
      controller.handlePanStart(piece0.center);
      controller.handlePanUpdate(layout.cellCenter(0, 0));
      controller.handlePanCancel();
      expect(controller.draggingPieceId, isNull);
      expect(returnedPieces, contains(0));
      expect(piece0.center, piece0.trayHomeCenter);

      controller.dispose();
      await spySocket.disconnect();
    });

    test('end-to-end with MockSocketService on 5x5 grid: wrong drop returns to tray, all correct drops complete match', () async {
      final Uint8List bytes = await _createQuadrantPngBytes(500);
      final MockSocketService mockSocket = MockSocketService();
      await mockSocket.connect('127.0.0.1', 9090);
      mockSocket.configureMockBoard(rows: 5, cols: 5);

      final List<int> returnedPieces = <int>[];
      final PuzzleInitData initData = PuzzleInitData(
        roomId: 'room_5x5',
        matchId: 'match_5x5',
        imageId: 'img_5x5',
        gridRows: 5,
        gridCols: 5,
        shuffledPieceIds: List<int>.generate(25, (int i) => (i * 7) % 25),
        imageBytes: bytes,
      );

      final PuzzleBoardController controller = PuzzleBoardController(
        initData: initData,
        socketService: mockSocket,
        enableSystemSounds: false,
        dropRejectTimeout: const Duration(milliseconds: 40),
        onAnimateReturn: (PuzzlePieceState piece, ui.Offset from, ui.Offset to) {
          returnedPieces.add(piece.pieceId);
          piece.center = to;
        },
      );
      await controller.initialize();

      final PuzzleBoardLayout layout = PuzzleBoardLayout.compute(
        canvasSize: const ui.Size(1280, 760),
        rows: 5,
        cols: 5,
      );
      controller.updateLayout(layout);

      // 1. Thả mảnh 0 (đích 0,0) vào sai ô (4,4) -> không khóa, tự trả về khay sau timeout
      final PuzzlePieceState piece0 = controller.pieces.firstWhere((PuzzlePieceState p) => p.pieceId == 0);
      controller.handlePanStart(piece0.center);
      controller.handlePanUpdate(layout.cellCenter(4, 4));
      controller.handlePanEnd();

      await Future<void>.delayed(const Duration(milliseconds: 80));
      expect(piece0.isLocked, isFalse);
      expect(controller.lockedCount, 0);
      expect(returnedPieces, contains(0));
      expect(piece0.center, piece0.trayHomeCenter);

      // 2. Đặt đúng toàn bộ 25 mảnh lưới 5x5 -> tất cả khóa và hoàn thành 100%
      for (int id = 0; id < 25; id++) {
        final PuzzlePieceState piece = controller.pieces.firstWhere((PuzzlePieceState p) => p.pieceId == id);
        controller.handlePanStart(piece.center);
        controller.handlePanUpdate(layout.cellCenter(id ~/ 5, id % 5));
        controller.handlePanEnd();
        await Future<void>.delayed(Duration.zero);

        expect(piece.isLocked, isTrue);
        expect(controller.lockedCount, id + 1);
      }

      expect(controller.isCompleted, isTrue);
      expect(controller.progressNotifier.value.isCompleted, isTrue);

      controller.dispose();
      await mockSocket.disconnect();
    });
  });

  group('Widget Integration: PuzzleCanvasWidget mouse drag on Desktop viewport', () {
    testWidgets('drags a piece from tray to target grid cell and updates progress pill', (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final Uint8List bytes = await tester.runAsync(() => _createQuadrantPngBytes(400)) ?? Uint8List(0);
      final MockSocketService mockSocket = MockSocketService();
      await tester.runAsync(() => mockSocket.connect('127.0.0.1', 9090));
      mockSocket.configureMockBoard(rows: 4, cols: 4);
      addTearDown(() => mockSocket.disconnect());

      final List<int> shuffled = List<int>.generate(16, (int i) => i);
      final PuzzleInitData initData = PuzzleInitData(
        roomId: 'room_widget',
        matchId: 'match_widget',
        imageId: 'img_widget',
        gridRows: 4,
        gridCols: 4,
        shuffledPieceIds: shuffled,
        imageBytes: bytes,
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: PuzzleCanvasWidget(
              initData: initData,
              socketService: mockSocket,
              enableSystemSounds: false,
            ),
          ),
        ),
      );

      // Chờ ImageSlicer bất đồng bộ hoàn tất
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 120)));
      await tester.pump();

      expect(find.byKey(const Key('puzzle_canvas_gesture')), findsOneWidget);
      expect(find.textContaining('Đã khóa: 0 / 16'), findsOneWidget);

      // Tính đúng tọa độ slot 0 (pieceId = 0) và ô đích (0, 0) trên canvas
      final RenderBox canvasBox = tester.renderObject<RenderBox>(find.byKey(const Key('puzzle_canvas_gesture')));
      final PuzzleBoardLayout layout = PuzzleBoardLayout.compute(
        canvasSize: canvasBox.size,
        rows: 4,
        cols: 4,
      );

      final Offset startGlobal = canvasBox.localToGlobal(layout.traySlotCenter(0));
      final Offset endGlobal = canvasBox.localToGlobal(layout.cellCenter(0, 0));

      final TestGesture gesture = await tester.startGesture(startGlobal);
      await tester.pump();
      await gesture.moveTo(endGlobal);
      await tester.pump();
      await gesture.up();
      await tester.pump();

      expect(find.textContaining('Đã khóa: 1 / 16'), findsOneWidget);
    });
  });
}
