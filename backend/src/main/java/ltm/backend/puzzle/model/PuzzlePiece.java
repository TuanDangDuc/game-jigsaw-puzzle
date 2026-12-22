package ltm.backend.puzzle.model;

/**
 * Định nghĩa bất biến của 1 mảnh ghép gốc trong bộ đề.
 */
public record PuzzlePiece(
        int pieceId,
        int targetRow,
        int targetCol
) {
    public PuzzlePiece {
        if (pieceId < 0) {
            throw new IllegalArgumentException("pieceId must be >= 0: " + pieceId);
        }
        if (targetRow < 0 || targetCol < 0) {
            throw new IllegalArgumentException(
                    "targetRow and targetCol must be >= 0: (" + targetRow + ", " + targetCol + ")");
        }
    }
}
