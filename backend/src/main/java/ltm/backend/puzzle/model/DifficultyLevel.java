package ltm.backend.puzzle.model;

import lombok.Getter;
import lombok.RequiredArgsConstructor;

@Getter
@RequiredArgsConstructor
public enum DifficultyLevel {
    EASY(4, 4, 120000L),    // 4x4 = 16 mảnh, 2 phút
    MEDIUM(5, 5, 180000L),  // 5x5 = 25 mảnh, 3 phút
    HARD(6, 6, 300000L);    // 6x6 = 36 mảnh, 5 phút

    private final int rows;
    private final int cols;
    private final long defaultDurationMs;

    public int getTotalPieces() {
        return rows * cols;
    }
}