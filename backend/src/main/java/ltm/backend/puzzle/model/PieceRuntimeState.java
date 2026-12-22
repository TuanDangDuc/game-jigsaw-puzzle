package ltm.backend.puzzle.model;

import lombok.Getter;

/**
 * Trạng thái động (tọa độ hiện tại, thứ tự khởi đầu và trạng thái khóa) của 1 mảnh ghép
 * trên bàn chơi riêng của từng người chơi.
 */
@Getter
public class PieceRuntimeState {
    private final int pieceId;
    private final int initialIndex;
    private double x;
    private double y;
    private boolean locked;

    public PieceRuntimeState(int pieceId, int initialIndex, double initialX, double initialY) {
        this.pieceId = pieceId;
        this.initialIndex = initialIndex;
        this.x = initialX;
        this.y = initialY;
        this.locked = false;
    }

    private PieceRuntimeState(int pieceId, int initialIndex, double x, double y, boolean locked) {
        this.pieceId = pieceId;
        this.initialIndex = initialIndex;
        this.x = x;
        this.y = y;
        this.locked = locked;
    }

    public void updatePosition(double x, double y) {
        if (!this.locked) {
            this.x = x;
            this.y = y;
        }
    }

    public void lockAt(double targetCenterX, double targetCenterY) {
        this.x = targetCenterX;
        this.y = targetCenterY;
        this.locked = true;
    }

    /**
     * Tạo bản sao độc lập để gửi snapshot (0x0F BOARD_STATE_SYNC) an toàn đa luồng.
     */
    public PieceRuntimeState copy() {
        return new PieceRuntimeState(pieceId, initialIndex, x, y, locked);
    }
}
