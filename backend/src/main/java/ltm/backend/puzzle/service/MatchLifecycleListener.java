package ltm.backend.puzzle.service;

import ltm.backend.puzzle.model.GameRoomState;

/**
 * Điểm nối ranh giới (hook) vòng đời trận đấu để các module khác (vd #17 đếm ngược & GAME_OVER)
 * đăng ký lắng nghe mà không làm phình trách nhiệm của lớp truyền ảnh (#14) hay xác thực mảnh (#15).
 */
public interface MatchLifecycleListener {

    /**
     * Được gọi đúng 1 lần khi cả 2 người chơi đã gửi 0x18 CLIENT_READY và phòng chuyển sang PLAYING.
     */
    default void onBothPlayersReady(GameRoomState room) {}

    /**
     * Được gọi khi 1 người chơi hoàn thành 100% bảng ghép của mình.
     */
    default void onPlayerBoardCompleted(GameRoomState room, String winnerId) {}
}
