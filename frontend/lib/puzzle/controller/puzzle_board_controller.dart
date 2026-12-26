import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:frontend/network/message_type.dart';
import 'package:frontend/network/packet.dart';
import 'package:frontend/network/socket_service.dart';
import 'package:frontend/puzzle/layout/puzzle_board_layout.dart';
import 'package:frontend/puzzle/models/piece_move_payload.dart';
import 'package:frontend/puzzle/models/puzzle_init_data.dart';
import 'package:frontend/puzzle/models/puzzle_piece_state.dart';
import 'package:frontend/puzzle/services/image_slicer.dart';
import 'package:frontend/puzzle/widgets/puzzle_board_painter.dart';

typedef ReturnAnimationTrigger = void Function(
  PuzzlePieceState piece,
  ui.Offset from,
  ui.Offset to,
);

typedef PuzzleProgress = ({int lockedCount, int totalPieces, bool isCompleted});

class PuzzleBoardController extends ChangeNotifier implements PuzzleBoardViewState {
  final PuzzleInitData initData;
  final SocketService socketService;
  final ReturnAnimationTrigger onAnimateReturn;
  final Duration dropRejectTimeout;
  final bool enableSystemSounds;

  final ValueNotifier<bool> readyNotifier = ValueNotifier<bool>(false);
  final ValueNotifier<bool> draggingNotifier = ValueNotifier<bool>(false);
  late final ValueNotifier<PuzzleProgress> progressNotifier;

  SlicedPuzzleImages? _slicedImages;
  final List<PuzzlePieceState> _pieces = <PuzzlePieceState>[];
  final Map<int, Timer> _pendingDropTimers = <int, Timer>{};

  PuzzleBoardLayout? _layout;
  int? _draggingPieceId;
  ui.Offset _dragGrabOffset = ui.Offset.zero;
  GridCell? _hoverCell;
  GridCell? _flashCorrectCell;
  GridCell? _flashWrongCell;

  int _lockedCount = 0;
  bool _isCompleted = false;
  bool _isDisposed = false;

  StreamSubscription<Packet>? _packetSub;
  Timer? _flashTimer;

  PuzzleBoardController({
    required this.initData,
    required this.socketService,
    required this.onAnimateReturn,
    this.dropRejectTimeout = const Duration(milliseconds: 180),
    this.enableSystemSounds = true,
  }) {
    progressNotifier = ValueNotifier<PuzzleProgress>((
      lockedCount: 0,
      totalPieces: initData.totalPieces,
      isCompleted: false,
    ));
  }

  @override
  ui.Image? get sourceImage => _slicedImages?.sourceImage;

  @override
  List<PuzzlePieceState> get pieces => _pieces;

  @override
  int? get draggingPieceId => _draggingPieceId;

  @override
  GridCell? get hoverCell => _hoverCell;

  @override
  GridCell? get flashCorrectCell => _flashCorrectCell;

  @override
  GridCell? get flashWrongCell => _flashWrongCell;

  bool get isReady => readyNotifier.value;
  int get lockedCount => _lockedCount;
  bool get isCompleted => _isCompleted;

  Future<void> initialize() async {
    final SlicedPuzzleImages sliced = await ImageSlicer.slice(
      imageBytes: initData.imageBytes,
      rows: initData.gridRows,
      cols: initData.gridCols,
    );

    if (_isDisposed) {
      sliced.dispose();
      return;
    }

    _slicedImages?.dispose();
    _slicedImages = sliced;
    _pieces.clear();

    // Sắp xếp mảnh vào Piece Tray theo đúng thứ tự mảng shuffledPieceIds
    for (int trayIndex = 0; trayIndex < initData.shuffledPieceIds.length; trayIndex++) {
      final int pieceId = initData.shuffledPieceIds[trayIndex];
      final ui.Image? pieceImage = sliced.piecesById[pieceId];
      if (pieceImage == null) continue;

      _pieces.add(
        PuzzlePieceState(
          pieceId: pieceId,
          targetRow: pieceId ~/ initData.gridCols,
          targetCol: pieceId % initData.gridCols,
          trayIndex: trayIndex,
          image: pieceImage,
        ),
      );
    }

    await _packetSub?.cancel();
    _packetSub = socketService.onPacket.listen(_handleIncomingPacket);

    if (_layout != null) {
      updateLayout(_layout!, forceResetLoose: true);
    }

    readyNotifier.value = true;
    notifyListeners();
  }

  /// Đồng bộ vị trí các slot khi khởi tạo hoặc khi người dùng resize cửa sổ Desktop.
  void updateLayout(PuzzleBoardLayout newLayout, {bool forceResetLoose = false}) {
    final bool isFirstLayout = _layout == null || forceResetLoose;
    _layout = newLayout;

    for (final PuzzlePieceState piece in _pieces) {
      piece.trayHomeCenter = newLayout.traySlotCenter(piece.trayIndex);
      if (piece.isLocked) {
        piece.center = newLayout.cellCenter(piece.targetRow, piece.targetCol);
      } else if (isFirstLayout ||
          (piece.pieceId != _draggingPieceId && !piece.isPendingValidation)) {
        piece.center = piece.trayHomeCenter;
      }
    }
  }

  /// onPanStart: Hit-test ngược từ lớp trên cùng xuống, bỏ qua mảnh đã khóa, nâng lên z-index cao nhất.
  void handlePanStart(ui.Offset localPos) {
    final PuzzleBoardLayout? layout = _layout;
    if (layout == null || !isReady || _isCompleted) return;

    for (int i = _pieces.length - 1; i >= 0; i--) {
      final PuzzlePieceState piece = _pieces[i];
      if (piece.isLocked || piece.isPendingValidation) continue;

      final double side = layout.targetBoardRect.contains(piece.center)
          ? layout.cellSize
          : layout.trayPieceSize;
      final ui.Rect hitRect = ui.Rect.fromCenter(
        center: piece.center,
        width: side,
        height: side,
      );

      if (hitRect.contains(localPos)) {
        // Nâng mảnh lên lớp trên cùng (cuối danh sách -> z-index cao nhất)
        _pieces.removeAt(i);
        _pieces.add(piece);

        _draggingPieceId = piece.pieceId;
        _dragGrabOffset = piece.center - localPos;
        _hoverCell = layout.hitTestTargetCell(piece.center);
        draggingNotifier.value = true;
        notifyListeners();
        return;
      }
    }
  }

  /// onPanUpdate: Di chuyển mảnh theo con trỏ chuột (chỉ kích hoạt repaint Canvas ở 60fps).
  void handlePanUpdate(ui.Offset localPos) {
    final PuzzleBoardLayout? layout = _layout;
    if (layout == null || _draggingPieceId == null) return;

    final PuzzlePieceState? piece = _findPieceById(_draggingPieceId!);
    if (piece == null || piece.isLocked) return;

    final ui.Offset nextCenter = localPos + _dragGrabOffset;
    piece.center = ui.Offset(
      nextCenter.dx.clamp(0.0, layout.canvasSize.width),
      nextCenter.dy.clamp(0.0, layout.canvasSize.height),
    );
    _hoverCell = layout.hitTestTargetCell(piece.center);
    notifyListeners();
  }

  /// onPanEnd: Xác định ô (targetRow, targetCol) mảnh rơi vào và phát PIECE_MOVE qua SocketService.
  void handlePanEnd() {
    final PuzzleBoardLayout? layout = _layout;
    if (layout == null || _draggingPieceId == null) return;

    final PuzzlePieceState? piece = _findPieceById(_draggingPieceId!);
    _draggingPieceId = null;
    _hoverCell = null;
    draggingNotifier.value = false;

    if (piece == null || piece.isLocked) {
      notifyListeners();
      return;
    }

    final GridCell? droppedCell = layout.hitTestTargetCell(piece.center);
    if (droppedCell == null) {
      onAnimateReturn(piece, piece.center, piece.trayHomeCenter);
      notifyListeners();
      return;
    }

    piece.isPendingValidation = true;
    final ui.Offset norm = layout.toNormalizedBoardCoords(piece.center);

    final PieceMovePayload payload = PieceMovePayload(
      roomId: initData.roomId,
      matchId: initData.matchId,
      pieceId: piece.pieceId,
      targetRow: droppedCell.row,
      targetCol: droppedCell.col,
      normalizedX: norm.dx,
      normalizedY: norm.dy,
      isDrop: true,
      clientTimestamp: DateTime.now().toUtc().millisecondsSinceEpoch,
    );

    socketService.send(MessageType.pieceMove, payload.toJson());

    // Nếu không nhận được 0x0E PIECE_LOCKED sau dropRejectTimeout -> đặt sai -> trả về khay
    _pendingDropTimers[piece.pieceId]?.cancel();
    _pendingDropTimers[piece.pieceId] = Timer(dropRejectTimeout, () {
      _pendingDropTimers.remove(piece.pieceId);
      if (_isDisposed || piece.isLocked || !piece.isPendingValidation) return;

      piece.isPendingValidation = false;
      _playSound(SystemSoundType.alert);
      _triggerFlash(wrong: droppedCell);
      onAnimateReturn(piece, piece.center, piece.trayHomeCenter);
      notifyListeners();
    });

    notifyListeners();
  }

  /// onPanCancel: Trả mảnh về khay nếu cửa sổ mất tiêu điểm giữa chừng, tránh dính mảnh.
  void handlePanCancel() {
    if (_draggingPieceId == null) return;
    final PuzzlePieceState? piece = _findPieceById(_draggingPieceId!);
    _draggingPieceId = null;
    _hoverCell = null;
    draggingNotifier.value = false;

    if (piece != null && !piece.isLocked) {
      onAnimateReturn(piece, piece.center, piece.trayHomeCenter);
    }
    notifyListeners();
  }

  /// Kích hoạt repaint CustomPainter cho từng frame của animation trượt về khay.
  void requestRepaint() {
    if (!_isDisposed) {
      notifyListeners();
    }
  }

  void _handleIncomingPacket(Packet packet) {
    if (_isDisposed) return;
    final PuzzleBoardLayout? layout = _layout;
    final Map<String, dynamic>? json = packet.json;
    if (layout == null || json == null) return;

    if (packet.type == MessageType.pieceLocked) {
      final int pieceId = (json['pieceId'] as int?) ?? -1;
      final PuzzlePieceState? piece = _findPieceById(pieceId);
      if (piece == null) return;

      _pendingDropTimers.remove(pieceId)?.cancel();

      final int row = (json['targetRow'] as int?) ?? piece.targetRow;
      final int col = (json['targetCol'] as int?) ?? piece.targetCol;

      piece.isPendingValidation = false;
      piece.isLocked = true;
      piece.center = layout.cellCenter(row, col);

      _lockedCount = (json['lockedCount'] as int?) ?? (_lockedCount + 1);
      if (_lockedCount >= initData.totalPieces) {
        _isCompleted = true;
      }
      _syncProgress();

      _playSound(SystemSoundType.click);
      _triggerFlash(correct: GridCell(row, col));
      notifyListeners();
    } else if (packet.type == MessageType.gameOver) {
      _isCompleted = true;
      _syncProgress();
      notifyListeners();
    }
  }

  void _syncProgress() {
    progressNotifier.value = (
      lockedCount: _lockedCount,
      totalPieces: initData.totalPieces,
      isCompleted: _isCompleted,
    );
  }

  void _playSound(SystemSoundType type) {
    if (enableSystemSounds) {
      SystemSound.play(type);
    }
  }

  void _triggerFlash({GridCell? correct, GridCell? wrong}) {
    _flashTimer?.cancel();
    _flashCorrectCell = correct;
    _flashWrongCell = wrong;
    _flashTimer = Timer(const Duration(milliseconds: 240), () {
      if (_isDisposed) return;
      _flashCorrectCell = null;
      _flashWrongCell = null;
      notifyListeners();
    });
  }

  PuzzlePieceState? _findPieceById(int pieceId) {
    for (final PuzzlePieceState piece in _pieces) {
      if (piece.pieceId == pieceId) return piece;
    }
    return null;
  }

  @override
  void dispose() {
    _isDisposed = true;
    _flashTimer?.cancel();
    for (final Timer timer in _pendingDropTimers.values) {
      timer.cancel();
    }
    _pendingDropTimers.clear();
    _packetSub?.cancel();
    _slicedImages?.dispose();
    readyNotifier.dispose();
    draggingNotifier.dispose();
    progressNotifier.dispose();
    super.dispose();
  }
}
