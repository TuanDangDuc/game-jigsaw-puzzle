import 'dart:typed_data';

class PuzzleInitData {
  final String roomId;
  final String matchId;
  final String imageId;
  final int gridRows;
  final int gridCols;
  final List<int> shuffledPieceIds;
  final Uint8List imageBytes;

  const PuzzleInitData({
    required this.roomId,
    required this.matchId,
    required this.imageId,
    required this.gridRows,
    required this.gridCols,
    required this.shuffledPieceIds,
    required this.imageBytes,
  });

  int get totalPieces => gridRows * gridCols;
}
