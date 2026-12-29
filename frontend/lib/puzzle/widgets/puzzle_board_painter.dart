import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:frontend/puzzle/layout/puzzle_board_layout.dart';
import 'package:frontend/puzzle/models/puzzle_piece_state.dart';
import 'package:frontend/ui/app_theme.dart';

/// Hợp đồng chỉ đọc mà PuzzleBoardPainter lắng nghe để repaint trực tiếp ở 60fps
/// mà không cần rebuild toàn bộ cây Widget khi kéo chuột.
abstract interface class PuzzleBoardViewState implements Listenable {
  ui.Image? get sourceImage;
  List<PuzzlePieceState> get pieces;
  int? get draggingPieceId;
  GridCell? get hoverCell;
  GridCell? get flashCorrectCell;
  GridCell? get flashWrongCell;
}

class PuzzleBoardPainter extends CustomPainter {
  final PuzzleBoardViewState viewState;
  final PuzzleBoardLayout layout;

  PuzzleBoardPainter({
    required this.viewState,
    required this.layout,
  }) : super(repaint: viewState);

  @override
  void paint(Canvas canvas, Size size) {
    final ui.Image? sourceImage = viewState.sourceImage;
    if (sourceImage == null) return;

    _drawTargetGrid(canvas, sourceImage);
    _drawTrayArea(canvas);

    // Lớp 1 (dưới): Các mảnh đã khóa sát khít ô lưới đích (không bao giờ che mảnh đang kéo)
    for (final PuzzlePieceState piece in viewState.pieces) {
      if (piece.isLocked) {
        _drawPiece(canvas, piece, drawSize: layout.cellSize, elevated: false);
      }
    }

    // Lớp 2 (trên): Các mảnh chưa khóa theo đúng z-order (mảnh đang kéo nằm cuối -> z-index cao nhất)
    final int? activeId = viewState.draggingPieceId;
    for (final PuzzlePieceState piece in viewState.pieces) {
      if (!piece.isLocked) {
        final bool isDragging = piece.pieceId == activeId;
        final double drawSize =
            (isDragging || layout.targetBoardRect.contains(piece.center))
                ? layout.cellSize
                : layout.trayPieceSize;
        _drawPiece(canvas, piece, drawSize: drawSize, elevated: isDragging);
      }
    }
  }

  void _drawTargetGrid(Canvas canvas, ui.Image sourceImage) {
    final Rect boardRect = layout.targetBoardRect;
    final RRect outerFrame = RRect.fromRectAndRadius(
      boardRect.inflate(6),
      const Radius.circular(14),
    );

    // Đổ bóng sticker đồng bộ AppTheme
    canvas.drawRRect(
      outerFrame.shift(const Offset(0, 4)),
      Paint()..color = AppColors.navy,
    );
    canvas.drawRRect(outerFrame, Paint()..color = AppColors.card);
    canvas.drawRRect(
      outerFrame,
      Paint()
        ..color = AppColors.navy
        ..strokeWidth = 2.2
        ..style = PaintingStyle.stroke,
    );

    // Ảnh gốc mờ nhẹ phía dưới hỗ trợ căn mảnh
    canvas.drawImageRect(
      sourceImage,
      Rect.fromLTWH(0, 0, sourceImage.width.toDouble(), sourceImage.height.toDouble()),
      boardRect,
      Paint()
        ..filterQuality = FilterQuality.medium
        ..color = Colors.white.withValues(alpha: 0.16),
    );

    // Highlight ô đích đang được kéo qua (hover)
    final GridCell? hover = viewState.hoverCell;
    if (hover != null) {
      canvas.drawRect(
        layout.cellRect(hover.row, hover.col),
        Paint()..color = AppColors.yellow.withValues(alpha: 0.32),
      );
    }

    // Phản hồi chớp màu khi đặt đúng / đặt sai
    final GridCell? correctCell = viewState.flashCorrectCell;
    if (correctCell != null) {
      canvas.drawRect(
        layout.cellRect(correctCell.row, correctCell.col),
        Paint()..color = AppColors.mint.withValues(alpha: 0.42),
      );
    }

    final GridCell? wrongCell = viewState.flashWrongCell;
    if (wrongCell != null) {
      canvas.drawRect(
        layout.cellRect(wrongCell.row, wrongCell.col),
        Paint()..color = AppColors.errorInk.withValues(alpha: 0.34),
      );
    }

    // Đường kẻ lưới M x N
    final Paint gridPaint = Paint()
      ..color = AppColors.navy.withValues(alpha: 0.25)
      ..strokeWidth = 1.2
      ..style = PaintingStyle.stroke;

    for (int r = 0; r <= layout.rows; r++) {
      final double y = boardRect.top + r * layout.cellSize;
      canvas.drawLine(Offset(boardRect.left, y), Offset(boardRect.right, y), gridPaint);
    }
    for (int c = 0; c <= layout.cols; c++) {
      final double x = boardRect.left + c * layout.cellSize;
      canvas.drawLine(Offset(x, boardRect.top), Offset(x, boardRect.bottom), gridPaint);
    }

    canvas.drawRect(
      boardRect,
      Paint()
        ..color = AppColors.navy
        ..strokeWidth = 1.8
        ..style = PaintingStyle.stroke,
    );
  }

  void _drawTrayArea(Canvas canvas) {
    final RRect trayRRect = RRect.fromRectAndRadius(layout.trayRect, const Radius.circular(18));

    canvas.drawRRect(
      trayRRect.shift(const Offset(0, 4)),
      Paint()..color = AppColors.navy,
    );
    canvas.drawRRect(trayRRect, Paint()..color = AppColors.cream);
    canvas.drawRRect(
      trayRRect,
      Paint()
        ..color = AppColors.navy
        ..strokeWidth = 2.0
        ..style = PaintingStyle.stroke,
    );

    // Khung slot mờ định vị từng ô trong khay chứa
    final Paint slotFill = Paint()..color = AppColors.navy.withValues(alpha: 0.06);
    final Paint slotBorder = Paint()
      ..color = AppColors.navy.withValues(alpha: 0.16)
      ..strokeWidth = 1.0
      ..style = PaintingStyle.stroke;

    final int total = layout.rows * layout.cols;
    for (int i = 0; i < total; i++) {
      final Offset c = layout.traySlotCenter(i);
      final RRect slotRRect = RRect.fromRectAndRadius(
        Rect.fromCenter(center: c, width: layout.trayPieceSize, height: layout.trayPieceSize),
        const Radius.circular(6),
      );
      canvas.drawRRect(slotRRect, slotFill);
      canvas.drawRRect(slotRRect, slotBorder);
    }
  }

  void _drawPiece(
    Canvas canvas,
    PuzzlePieceState piece, {
    required double drawSize,
    required bool elevated,
  }) {
    final double side = elevated ? drawSize * 1.04 : drawSize;
    final Rect dstRect = Rect.fromCenter(center: piece.center, width: side, height: side);
    final Rect srcRect = Rect.fromLTWH(
      0,
      0,
      piece.image.width.toDouble(),
      piece.image.height.toDouble(),
    );

    if (elevated) {
      canvas.drawRect(
        dstRect.shift(const Offset(4, 6)),
        Paint()
          ..color = AppColors.navy.withValues(alpha: 0.38)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8),
      );
    }

    canvas.drawImageRect(
      piece.image,
      srcRect,
      dstRect,
      Paint()
        ..isAntiAlias = true
        ..filterQuality = FilterQuality.high,
    );

    if (!piece.isLocked) {
      canvas.drawRect(
        dstRect,
        Paint()
          ..color = elevated ? AppColors.yellow : AppColors.navy.withValues(alpha: 0.75)
          ..strokeWidth = elevated ? 2.6 : 1.2
          ..style = PaintingStyle.stroke,
      );
    }
  }

  @override
  bool shouldRepaint(covariant PuzzleBoardPainter oldDelegate) {
    return oldDelegate.layout.canvasSize != layout.canvasSize ||
        oldDelegate.layout.rows != layout.rows ||
        oldDelegate.layout.cols != layout.cols ||
        oldDelegate.viewState != viewState;
  }
}
