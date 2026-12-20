package ltm.backend.puzzle.model;

import java.util.Collections;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.Objects;

/**
 * Bộ đề bất biến của 1 trận đấu — dùng chung cho Player A, Player B và toàn bộ Spectator.
 */
public record PuzzleDefinition(
        PuzzleImage image,
        DifficultyLevel difficulty,
        long seed,
        List<PuzzlePiece> pieces,           // Chỉ số i ứng với pieceId = i
        List<Integer> shuffledPieceIds      // Thứ tự xáo trộn ban đầu trên khay/bàn
) {
    public PuzzleDefinition {
        Objects.requireNonNull(image, "image must not be null");
        Objects.requireNonNull(difficulty, "difficulty must not be null");
        Objects.requireNonNull(pieces, "pieces must not be null");
        Objects.requireNonNull(shuffledPieceIds, "shuffledPieceIds must not be null");

        int expectedTotal = difficulty.getTotalPieces();
        if (pieces.size() != expectedTotal) {
            throw new IllegalArgumentException(
                    "pieces size (" + pieces.size() + ") does not match totalPieces (" + expectedTotal + ")");
        }
        if (shuffledPieceIds.size() != expectedTotal) {
            throw new IllegalArgumentException(
                    "shuffledPieceIds size (" + shuffledPieceIds.size()
                            + ") does not match totalPieces (" + expectedTotal + ")");
        }

        pieces = List.copyOf(pieces);
        shuffledPieceIds = List.copyOf(shuffledPieceIds);
    }

    public int getGridRows() {
        return difficulty.getRows();
    }

    public int getGridCols() {
        return difficulty.getCols();
    }

    public int getTotalPieces() {
        return difficulty.getTotalPieces();
    }

    public PuzzlePiece getPiece(int pieceId) {
        if (pieceId < 0 || pieceId >= pieces.size()) {
            throw new IllegalArgumentException("Invalid pieceId: " + pieceId);
        }
        return pieces.get(pieceId);
    }

    /**
     * Trả về vị trí ban đầu (initialIndex) của pieceId trong mảng đã xáo trộn.
     */
    public int getInitialIndexOf(int pieceId) {
        int idx = shuffledPieceIds.indexOf(pieceId);
        if (idx < 0) {
            throw new IllegalArgumentException("pieceId not found in shuffledPieceIds: " + pieceId);
        }
        return idx;
    }

    /**
     * Trả về ánh xạ bất biến pieceId -> initialIndex theo thứ tự mảng đã xáo trộn.
     */
    public Map<Integer, Integer> getInitialIndexByPieceId() {
        Map<Integer, Integer> map = new LinkedHashMap<>(shuffledPieceIds.size());
        for (int initialIndex = 0; initialIndex < shuffledPieceIds.size(); initialIndex++) {
            map.put(shuffledPieceIds.get(initialIndex), initialIndex);
        }
        return Collections.unmodifiableMap(map);
    }
}
