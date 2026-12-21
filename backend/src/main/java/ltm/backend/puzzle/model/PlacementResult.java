package ltm.backend.puzzle.model;

/**
 * Kết quả xác thực thao tác đặt mảnh ghép phía Server (Server-Side Validation).
 * Đủ thông tin để dựng gói 0x0E PIECE_LOCKED và kích hoạt 0x13 GAME_OVER.
 */
public record PlacementResult(
        Status status,
        int pieceId,
        int targetRow,
        int targetCol,
        int lockedCount,
        int totalPieces
) {
    public enum Status {
        LOCKED,          // Đặt đúng vị trí và vừa khóa mảnh này
        COMPLETED,       // Đặt đúng mảnh cuối cùng -> hoàn thành 100% bàn chơi
        NOT_MATCHED,     // Đặt sai vị trí hoặc lệch ngoài ngưỡng dung sai
        ALREADY_LOCKED,  // Mảnh này đã khóa từ trước (chống spam cộng trùng lockedCount)
        INVALID_PIECE,   // pieceId không tồn tại trong bộ đề
        OUT_OF_BOUNDS    // Chỉ số ô hoặc tọa độ nằm ngoài biên bàn chơi
    }

    public boolean isNewlyLocked() {
        return status == Status.LOCKED || status == Status.COMPLETED;
    }

    public boolean isBoardCompleted() {
        return status == Status.COMPLETED;
    }
}

