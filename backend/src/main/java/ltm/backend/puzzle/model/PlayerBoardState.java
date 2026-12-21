package ltm.backend.puzzle.model;

import java.util.ArrayList;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.Objects;

import lombok.Getter;

/**
 * Trạng thái bàn chơi riêng của 1 người chơi trong phòng đấu.
 * Khởi tạo từ cùng một PuzzleDefinition bất biến của phòng, nhưng lưu tọa độ,
 * trạng thái khóa và xác thực đặt mảnh độc lập cho từng người chơi.
 */
public class PlayerBoardState {
    private static final double EPSILON = 1e-9;

    @Getter
    private final String playerId;
    @Getter
    private final String nickname;
    @Getter
    private final PuzzleDefinition definition;
    @Getter
    private final double snapToleranceRatio;

    private final Map<Integer, PieceRuntimeState> pieceStates = new LinkedHashMap<>();
    private int lockedCount = 0;

    @Getter
    private volatile boolean connected = true;

    public PlayerBoardState(
            String playerId,
            String nickname,
            PuzzleDefinition definition,
            double snapToleranceRatio
    ) {
        this.playerId = Objects.requireNonNull(playerId, "playerId must not be null");
        this.nickname = Objects.requireNonNull(nickname, "nickname must not be null");
        this.definition = Objects.requireNonNull(definition, "definition must not be null");
        if (!Double.isFinite(snapToleranceRatio) || snapToleranceRatio < 0.0 || snapToleranceRatio > 0.5) {
            throw new IllegalArgumentException(
                    "snapToleranceRatio must be in [0.0, 0.5]: " + snapToleranceRatio);
        }
        this.snapToleranceRatio = snapToleranceRatio;

        // Khởi tạo trạng thái ban đầu cho từng mảnh dựa theo mảng xáo trộn đồng bộ của phòng
        int cols = definition.getGridCols();
        int rows = definition.getGridRows();
        List<Integer> shuffled = definition.shuffledPieceIds();
        for (int initialIndex = 0; initialIndex < shuffled.size(); initialIndex++) {
            int pieceId = shuffled.get(initialIndex);
            int initRow = initialIndex / cols;
            int initCol = initialIndex % cols;
            double initX = (initCol + 0.5) / cols;
            double initY = (initRow + 0.5) / rows;
            pieceStates.put(pieceId, new PieceRuntimeState(pieceId, initialIndex, initX, initY));
        }
    }

    /**
     * Cập nhật tọa độ tạm khi người chơi đang kéo mảnh (isDrop = false).
     */
    public synchronized void updateDraggingPosition(int pieceId, double x, double y) {
        if (!Double.isFinite(x) || !Double.isFinite(y)) {
            return;
        }
        PieceRuntimeState state = pieceStates.get(pieceId);
        if (state != null && !state.isLocked()) {
            state.updatePosition(clamp01(x), clamp01(y));
        }
    }

    /**
     * Xác thực đặt mảnh theo chỉ số ô đích (droppedRow, droppedCol).
     * Đối chiếu với (targetRow, targetCol) gốc của pieceId, khóa mảnh nếu khớp chính xác
     * và kiểm tra điều kiện hoàn thành toàn bộ bàn chơi.
     */
    public synchronized PlacementResult validatePiecePlacement(int pieceId, int droppedRow, int droppedCol) {
        int rows = definition.getGridRows();
        int cols = definition.getGridCols();
        int totalPieces = definition.getTotalPieces();

        PieceRuntimeState state = pieceStates.get(pieceId);
        if (state == null) {
            return new PlacementResult(
                    PlacementResult.Status.INVALID_PIECE,
                    pieceId, -1, -1, lockedCount, totalPieces
            );
        }

        PuzzlePiece target = definition.getPiece(pieceId);

        if (state.isLocked()) {
            return new PlacementResult(
                    PlacementResult.Status.ALREADY_LOCKED,
                    pieceId, target.targetRow(), target.targetCol(), lockedCount, totalPieces
            );
        }

        if (droppedRow < 0 || droppedRow >= rows || droppedCol < 0 || droppedCol >= cols) {
            return new PlacementResult(
                    PlacementResult.Status.OUT_OF_BOUNDS,
                    pieceId, target.targetRow(), target.targetCol(), lockedCount, totalPieces
            );
        }

        if (droppedRow != target.targetRow() || droppedCol != target.targetCol()) {
            return new PlacementResult(
                    PlacementResult.Status.NOT_MATCHED,
                    pieceId, target.targetRow(), target.targetCol(), lockedCount, totalPieces
            );
        }

        // Khớp chính xác -> khóa mảnh về đúng tâm ô đích
        double targetCenterX = (target.targetCol() + 0.5) / cols;
        double targetCenterY = (target.targetRow() + 0.5) / rows;
        state.lockAt(targetCenterX, targetCenterY);
        lockedCount++;

        PlacementResult.Status status = isCompleted()
                ? PlacementResult.Status.COMPLETED
                : PlacementResult.Status.LOCKED;

        return new PlacementResult(
                status,
                pieceId,
                target.targetRow(),
                target.targetCol(),
                lockedCount,
                totalPieces
        );
    }

    /**
     * Xác thực đặt mảnh theo tọa độ chuẩn hóa [0.0, 1.0] nhận từ gói 0x0C PIECE_MOVE (isDrop = true).
     */
    public synchronized PlacementResult validatePiecePlacement(
            int pieceId,
            double normalizedX,
            double normalizedY
    ) {
        int rows = definition.getGridRows();
        int cols = definition.getGridCols();
        int totalPieces = definition.getTotalPieces();

        PieceRuntimeState state = pieceStates.get(pieceId);
        if (state == null) {
            return new PlacementResult(
                    PlacementResult.Status.INVALID_PIECE,
                    pieceId, -1, -1, lockedCount, totalPieces
            );
        }

        PuzzlePiece target = definition.getPiece(pieceId);

        if (state.isLocked()) {
            return new PlacementResult(
                    PlacementResult.Status.ALREADY_LOCKED,
                    pieceId, target.targetRow(), target.targetCol(), lockedCount, totalPieces
            );
        }

        if (!Double.isFinite(normalizedX) || !Double.isFinite(normalizedY)
                || normalizedX < 0.0 || normalizedX > 1.0
                || normalizedY < 0.0 || normalizedY > 1.0) {
            return new PlacementResult(
                    PlacementResult.Status.OUT_OF_BOUNDS,
                    pieceId, target.targetRow(), target.targetCol(), lockedCount, totalPieces
            );
        }

        double cellWidth = 1.0 / cols;
        double cellHeight = 1.0 / rows;
        double targetCenterX = (target.targetCol() + 0.5) * cellWidth;
        double targetCenterY = (target.targetRow() + 0.5) * cellHeight;

        double dx = Math.abs(normalizedX - targetCenterX);
        double dy = Math.abs(normalizedY - targetCenterY);

        if (dx <= snapToleranceRatio * cellWidth + EPSILON
                && dy <= snapToleranceRatio * cellHeight + EPSILON) {
            return validatePiecePlacement(pieceId, target.targetRow(), target.targetCol());
        }

        // Thả chưa khớp -> lưu vị trí mới để đồng bộ cho đối thủ và khán giả
        state.updatePosition(normalizedX, normalizedY);
        return new PlacementResult(
                PlacementResult.Status.NOT_MATCHED,
                pieceId, target.targetRow(), target.targetCol(), lockedCount, totalPieces
        );
    }

    /**
     * Kiểm tra điều kiện hoàn thành 100% toàn bộ bàn chơi của người chơi này.
     */
    public synchronized boolean isCompleted() {
        return lockedCount == definition.getTotalPieces();
    }

    public synchronized int getLockedCount() {
        return lockedCount;
    }

    public synchronized boolean isPieceLocked(int pieceId) {
        PieceRuntimeState state = pieceStates.get(pieceId);
        return state != null && state.isLocked();
    }

    public synchronized PieceRuntimeState getPieceStateSnapshot(int pieceId) {
        PieceRuntimeState state = pieceStates.get(pieceId);
        return state != null ? state.copy() : null;
    }

    /**
     * Tạo bản sao danh sách mảnh đã khóa để dựng gói 0x0F BOARD_STATE_SYNC an toàn đa luồng.
     */
    public synchronized List<PieceRuntimeState> getLockedPiecesSnapshot() {
        List<PieceRuntimeState> result = new ArrayList<>();
        for (PieceRuntimeState state : pieceStates.values()) {
            if (state.isLocked()) {
                result.add(state.copy());
            }
        }
        return result;
    }

    /**
     * Tạo bản sao danh sách mảnh chưa khóa để dựng gói 0x0F BOARD_STATE_SYNC an toàn đa luồng.
     */
    public synchronized List<PieceRuntimeState> getLoosePiecesSnapshot() {
        List<PieceRuntimeState> result = new ArrayList<>();
        for (PieceRuntimeState state : pieceStates.values()) {
            if (!state.isLocked()) {
                result.add(state.copy());
            }
        }
        return result;
    }

    public void setConnected(boolean connected) {
        this.connected = connected;
    }

    private double clamp01(double value) {
        return Math.max(0.0, Math.min(1.0, value));
    }
}
