import 'dart:math' as math;
import 'dart:ui' as ui;

class GridCell {
  final int row;
  final int col;

  const GridCell(this.row, this.col);

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is GridCell && row == other.row && col == other.col;

  @override
  int get hashCode => Object.hash(row, col);

  @override
  String toString() => 'GridCell(row: $row, col: $col)';
}

class PuzzleBoardLayout {
  final ui.Size canvasSize;
  final int rows;
  final int cols;
  final ui.Rect targetBoardRect;
  final ui.Rect trayRect;
  final double cellSize;
  final double trayPieceSize;
  final int trayCols;
  final int trayRows;

  const PuzzleBoardLayout._({
    required this.canvasSize,
    required this.rows,
    required this.cols,
    required this.targetBoardRect,
    required this.trayRect,
    required this.cellSize,
    required this.trayPieceSize,
    required this.trayCols,
    required this.trayRows,
  });

  factory PuzzleBoardLayout.compute({
    required ui.Size canvasSize,
    required int rows,
    required int cols,
  }) {
    const double outerPadding = 24.0;
    const double sectionGap = 28.0;

    final double availW = math.max(200.0, canvasSize.width - outerPadding * 2 - sectionGap);
    final double availH = math.max(200.0, canvasSize.height - outerPadding * 2);

    // Vùng 1 (Trái): Khung lưới đích M x N vuông, chiếm tối đa 56% chiều rộng khả dụng
    final double boardSide = math.min(availW * 0.56, availH);
    final double cellSize = boardSide / math.max(rows, cols);
    final double boardW = cellSize * cols;
    final double boardH = cellSize * rows;

    final double boardLeft = outerPadding;
    final double boardTop = outerPadding + (availH - boardH) / 2;
    final ui.Rect targetBoardRect = ui.Rect.fromLTWH(boardLeft, boardTop, boardW, boardH);

    // Vùng 2 (Phải): Khay chứa mảnh ghép (Piece Tray)
    final double trayLeft = targetBoardRect.right + sectionGap;
    final double trayW = math.max(120.0, canvasSize.width - outerPadding - trayLeft);
    final ui.Rect trayRect = ui.Rect.fromLTWH(trayLeft, outerPadding, trayW, availH);

    final int total = rows * cols;
    final int trayCols = cols;
    final int trayRows = (total / trayCols).ceil();
    const double trayInnerPad = 18.0;
    const double slotGap = 10.0;

    final double slotW = (trayRect.width - trayInnerPad * 2 - slotGap * (trayCols - 1)) / trayCols;
    final double slotH = (trayRect.height - trayInnerPad * 2 - slotGap * (trayRows - 1)) / trayRows;
    final double trayPieceSize = math.max(24.0, math.min(slotW, slotH));

    return PuzzleBoardLayout._(
      canvasSize: canvasSize,
      rows: rows,
      cols: cols,
      targetBoardRect: targetBoardRect,
      trayRect: trayRect,
      cellSize: cellSize,
      trayPieceSize: trayPieceSize,
      trayCols: trayCols,
      trayRows: trayRows,
    );
  }

  /// Tâm của ô (row, col) trên Khung lưới đích.
  ui.Offset cellCenter(int row, int col) {
    return ui.Offset(
      targetBoardRect.left + (col + 0.5) * cellSize,
      targetBoardRect.top + (row + 0.5) * cellSize,
    );
  }

  /// Hình chữ nhật chính xác của ô (row, col) trên Khung lưới đích.
  ui.Rect cellRect(int row, int col) {
    return ui.Rect.fromLTWH(
      targetBoardRect.left + col * cellSize,
      targetBoardRect.top + row * cellSize,
      cellSize,
      cellSize,
    );
  }

  /// Tâm của slot thứ trayIndex trong Piece Tray (căn giữa trong trayRect).
  ui.Offset traySlotCenter(int trayIndex) {
    const double slotGap = 10.0;
    final double contentW = trayCols * trayPieceSize + (trayCols - 1) * slotGap;
    final double contentH = trayRows * trayPieceSize + (trayRows - 1) * slotGap;
    final double startX = trayRect.left + (trayRect.width - contentW) / 2;
    final double startY = trayRect.top + (trayRect.height - contentH) / 2;

    final int r = trayIndex ~/ trayCols;
    final int c = trayIndex % trayCols;
    return ui.Offset(
      startX + c * (trayPieceSize + slotGap) + trayPieceSize / 2,
      startY + r * (trayPieceSize + slotGap) + trayPieceSize / 2,
    );
  }

  /// Tính ô (row, col) trên Target Grid mà tâm mảnh ghép đang rơi vào (null nếu nằm ngoài).
  GridCell? hitTestTargetCell(ui.Offset pieceCenter) {
    if (!targetBoardRect.contains(pieceCenter)) {
      return null;
    }
    final int col = ((pieceCenter.dx - targetBoardRect.left) / cellSize).floor().clamp(0, cols - 1);
    final int row = ((pieceCenter.dy - targetBoardRect.top) / cellSize).floor().clamp(0, rows - 1);
    return GridCell(row, col);
  }

  /// Quy đổi tâm mảnh sang tọa độ chuẩn hóa [0.0, 1.0] khớp 0x0C PIECE_MOVE trong PROTOCOL.md.
  ui.Offset toNormalizedBoardCoords(ui.Offset pieceCenter) {
    final double nx = ((pieceCenter.dx - targetBoardRect.left) / targetBoardRect.width).clamp(0.0, 1.0);
    final double ny = ((pieceCenter.dy - targetBoardRect.top) / targetBoardRect.height).clamp(0.0, 1.0);
    return ui.Offset(nx, ny);
  }
}
