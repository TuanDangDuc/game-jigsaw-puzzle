import 'dart:ui' as ui;

class PuzzlePieceState {
  final int pieceId;
  final int targetRow;
  final int targetCol;
  final int trayIndex;
  final ui.Image image;

  ui.Offset center;
  ui.Offset trayHomeCenter;
  bool isLocked;
  bool isPendingValidation;

  PuzzlePieceState({
    required this.pieceId,
    required this.targetRow,
    required this.targetCol,
    required this.trayIndex,
    required this.image,
    this.center = ui.Offset.zero,
    this.trayHomeCenter = ui.Offset.zero,
    this.isLocked = false,
    this.isPendingValidation = false,
  });
}
