import 'package:flutter/material.dart';
import 'package:frontend/network/socket_service.dart';
import 'package:frontend/puzzle/controller/puzzle_board_controller.dart';
import 'package:frontend/puzzle/layout/puzzle_board_layout.dart';
import 'package:frontend/puzzle/models/puzzle_init_data.dart';
import 'package:frontend/puzzle/models/puzzle_piece_state.dart';
import 'package:frontend/puzzle/widgets/puzzle_board_painter.dart';
import 'package:frontend/ui/app_theme.dart';

class PuzzleCanvasWidget extends StatefulWidget {
  final PuzzleInitData initData;
  final SocketService socketService;
  final Duration dropRejectTimeout;
  final bool enableSystemSounds;

  const PuzzleCanvasWidget({
    super.key,
    required this.initData,
    required this.socketService,
    this.dropRejectTimeout = const Duration(milliseconds: 180),
    this.enableSystemSounds = true,
  });

  @override
  State<PuzzleCanvasWidget> createState() => _PuzzleCanvasWidgetState();
}

class _PuzzleCanvasWidgetState extends State<PuzzleCanvasWidget>
    with SingleTickerProviderStateMixin {
  late final PuzzleBoardController _controller;
  late final AnimationController _returnAnimController;

  PuzzlePieceState? _returningPiece;
  Offset _returnFrom = Offset.zero;
  Offset _returnTo = Offset.zero;

  @override
  void initState() {
    super.initState();
    _returnAnimController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 220),
    )..addListener(_onReturnTick);

    _controller = PuzzleBoardController(
      initData: widget.initData,
      socketService: widget.socketService,
      onAnimateReturn: _startReturnAnimation,
      dropRejectTimeout: widget.dropRejectTimeout,
      enableSystemSounds: widget.enableSystemSounds,
    );
    _controller.initialize();
  }

  void _startReturnAnimation(PuzzlePieceState piece, Offset from, Offset to) {
    if (_returningPiece != null &&
        _returningPiece != piece &&
        !_returningPiece!.isLocked) {
      _returningPiece!.center = _returnTo;
    }
    _returningPiece = piece;
    _returnFrom = from;
    _returnTo = to;
    _returnAnimController.forward(from: 0.0);
  }

  void _onReturnTick() {
    final PuzzlePieceState? piece = _returningPiece;
    if (piece == null || piece.isLocked) return;

    final double t = Curves.easeOutCubic.transform(_returnAnimController.value);
    piece.center = Offset.lerp(_returnFrom, _returnTo, t)!;
    // Chỉ kích hoạt repaint CustomPainter, không gọi setState rebuild widget tree
    _controller.requestRepaint();
  }

  @override
  void dispose() {
    _returnAnimController.dispose();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 10, 24, 6),
          child: ValueListenableBuilder<PuzzleProgress>(
            valueListenable: _controller.progressNotifier,
            builder: (context, progress, _) {
              return Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  StickerPill(
                    key: const Key('puzzle_progress_pill'),
                    color: AppColors.card,
                    hasShadow: true,
                    child: Text(
                      'Lưới ${widget.initData.gridRows}x${widget.initData.gridCols}  •  '
                      'Đã khóa: ${progress.lockedCount} / ${progress.totalPieces}',
                      style: AppTheme.body(size: 14, weight: FontWeight.w800),
                    ),
                  ),
                  if (progress.isCompleted)
                    StickerPill(
                      key: const Key('puzzle_completed_badge'),
                      color: AppColors.mint,
                      hasShadow: true,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.emoji_events_rounded, size: 17, color: AppColors.navy),
                          const SizedBox(width: 6),
                          Text(
                            'HOÀN THÀNH!',
                            style: AppTheme.body(size: 13.5, weight: FontWeight.w800),
                          ),
                        ],
                      ),
                    ),
                ],
              );
            },
          ),
        ),
        Expanded(
          child: ValueListenableBuilder<bool>(
            valueListenable: _controller.readyNotifier,
            builder: (context, isReady, _) {
              if (!isReady) {
                return const Center(child: CircularProgressIndicator());
              }
              return LayoutBuilder(
                builder: (context, constraints) {
                  final PuzzleBoardLayout layout = PuzzleBoardLayout.compute(
                    canvasSize: constraints.biggest,
                    rows: widget.initData.gridRows,
                    cols: widget.initData.gridCols,
                  );
                  _controller.updateLayout(layout);

                  // Tách riêng CustomPaint để mọi frame kéo chuột chỉ repaint Canvas (60fps)
                  final Widget interactiveCanvas = GestureDetector(
                    key: const Key('puzzle_canvas_gesture'),
                    behavior: HitTestBehavior.opaque,
                    onPanStart: (DragStartDetails d) =>
                        _controller.handlePanStart(d.localPosition),
                    onPanUpdate: (DragUpdateDetails d) =>
                        _controller.handlePanUpdate(d.localPosition),
                    onPanEnd: (_) => _controller.handlePanEnd(),
                    onPanCancel: _controller.handlePanCancel,
                    child: CustomPaint(
                      key: const Key('puzzle_canvas_paint'),
                      size: constraints.biggest,
                      painter: PuzzleBoardPainter(
                        viewState: _controller,
                        layout: layout,
                      ),
                    ),
                  );

                  return ValueListenableBuilder<bool>(
                    valueListenable: _controller.draggingNotifier,
                    builder: (context, isDragging, child) {
                      return MouseRegion(
                        cursor: isDragging
                            ? SystemMouseCursors.grabbing
                            : SystemMouseCursors.grab,
                        child: child,
                      );
                    },
                    child: interactiveCanvas,
                  );
                },
              );
            },
          ),
        ),
      ],
    );
  }
}
