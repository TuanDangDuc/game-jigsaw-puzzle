package ltm.backend.puzzle;

import static org.junit.jupiter.api.Assertions.*;

import java.util.List;
import java.util.Optional;

import org.junit.jupiter.api.Test;

import ltm.backend.puzzle.model.DifficultyLevel;
import ltm.backend.puzzle.model.GameRoomState;
import ltm.backend.puzzle.model.PieceRuntimeState;
import ltm.backend.puzzle.model.PlacementResult;
import ltm.backend.puzzle.model.PlayerBoardState;
import ltm.backend.puzzle.model.PuzzleDefinition;
import ltm.backend.puzzle.model.PuzzleImage;
import ltm.backend.puzzle.model.PuzzlePiece;
import ltm.backend.puzzle.service.PuzzleGeneratorService;

class PlayerBoardStateTest {

    private PuzzleDefinition generateDefinition(DifficultyLevel level, long seed) {
        byte[] fakeBytes = new byte[70_000];
        PuzzleImage img = new PuzzleImage(
                "img_test_01",
                "img_test_01.jpg",
                fakeBytes,
                fakeBytes.length,
                32768,
                3,
                "b".repeat(64),
                1024,
                1024
        );
        return new PuzzleGeneratorService(null).generate(img, level, seed);
    }

    @Test
    void validateByGridCell_handlesWrongInvalidOutOfBoundsDuplicateAndComplete() {
        PuzzleDefinition def = generateDefinition(DifficultyLevel.EASY, 42L); // 4x4 = 16 mảnh
        PlayerBoardState board = new PlayerBoardState("usr_a", "Alice", def, 0.35);

        // pieceId không hợp lệ
        PlacementResult invalidNeg = board.validatePiecePlacement(-1, 0, 0);
        PlacementResult invalidHigh = board.validatePiecePlacement(16, 0, 0);
        assertEquals(PlacementResult.Status.INVALID_PIECE, invalidNeg.status());
        assertEquals(PlacementResult.Status.INVALID_PIECE, invalidHigh.status());
        assertFalse(invalidNeg.isNewlyLocked());

        // Chỉ số ô nằm ngoài lưới 4x4
        assertEquals(PlacementResult.Status.OUT_OF_BOUNDS, board.validatePiecePlacement(0, -1, 0).status());
        assertEquals(PlacementResult.Status.OUT_OF_BOUNDS, board.validatePiecePlacement(0, 4, 0).status());
        assertEquals(PlacementResult.Status.OUT_OF_BOUNDS, board.validatePiecePlacement(0, 0, 4).status());

        // Đặt sai ô cho mảnh 0 (đích là 0,0 nhưng thả vào 3,3)
        PlacementResult wrong = board.validatePiecePlacement(0, 3, 3);
        assertEquals(PlacementResult.Status.NOT_MATCHED, wrong.status());
        assertFalse(board.isPieceLocked(0));
        assertEquals(0, board.getLockedCount());
        assertFalse(board.isCompleted());

        // Đặt đúng lần lượt 15 mảnh đầu -> LOCKED
        int total = def.getTotalPieces();
        for (int pieceId = 0; pieceId < total - 1; pieceId++) {
            PuzzlePiece target = def.getPiece(pieceId);
            PlacementResult res = board.validatePiecePlacement(pieceId, target.targetRow(), target.targetCol());
            assertEquals(PlacementResult.Status.LOCKED, res.status());
            assertTrue(res.isNewlyLocked());
            assertFalse(res.isBoardCompleted());
            assertEquals(pieceId + 1, res.lockedCount());
            assertEquals(total, res.totalPieces());
            assertTrue(board.isPieceLocked(pieceId));
            assertFalse(board.isCompleted());

            // Kiểm tra mảnh đã khóa nằm đúng tâm ô đích
            PieceRuntimeState snap = board.getPieceStateSnapshot(pieceId);
            assertEquals((target.targetCol() + 0.5) / def.getGridCols(), snap.getX(), 1e-9);
            assertEquals((target.targetRow() + 0.5) / def.getGridRows(), snap.getY(), 1e-9);
        }

        // Đặt lại mảnh 0 đã khóa -> ALREADY_LOCKED (không tăng lockedCount)
        PlacementResult duplicate = board.validatePiecePlacement(0, 0, 0);
        assertEquals(PlacementResult.Status.ALREADY_LOCKED, duplicate.status());
        assertFalse(duplicate.isNewlyLocked());
        assertEquals(total - 1, board.getLockedCount());

        // Kéo mảnh đã khóa không làm đổi tọa độ
        double lockedX = board.getPieceStateSnapshot(0).getX();
        double lockedY = board.getPieceStateSnapshot(0).getY();
        board.updateDraggingPosition(0, 0.99, 0.99);
        assertEquals(lockedX, board.getPieceStateSnapshot(0).getX(), 1e-9);
        assertEquals(lockedY, board.getPieceStateSnapshot(0).getY(), 1e-9);

        // Đặt mảnh cuối cùng (mảnh 15: hàng 3, cột 3) -> COMPLETED
        PuzzlePiece lastPiece = def.getPiece(total - 1);
        PlacementResult finished = board.validatePiecePlacement(
                lastPiece.pieceId(), lastPiece.targetRow(), lastPiece.targetCol());
        assertEquals(PlacementResult.Status.COMPLETED, finished.status());
        assertTrue(finished.isNewlyLocked());
        assertTrue(finished.isBoardCompleted());
        assertEquals(total, finished.lockedCount());
        assertTrue(board.isCompleted());
        assertEquals(total, board.getLockedPiecesSnapshot().size());
        assertTrue(board.getLoosePiecesSnapshot().isEmpty());
    }

    @Test
    void validateByNormalizedCoords_respectsSnapToleranceAndUpdatesLoosePosition() {
        // Lưới EASY 4x4: w = h = 0.25. Mảnh 5 có đích (row=1, col=1) -> tâm (0.375, 0.375)
        // Với snapToleranceRatio = 0.35 -> sai số mỗi phía = 0.35 * 0.25 = 0.0875 -> [0.2875, 0.4625]
        PuzzleDefinition def = generateDefinition(DifficultyLevel.EASY, 99L);
        PlayerBoardState board = new PlayerBoardState("usr_a", "Alice", def, 0.35);

        // Ngoài biên [0.0, 1.0] hoặc NaN/Infinity -> OUT_OF_BOUNDS
        assertEquals(PlacementResult.Status.OUT_OF_BOUNDS, board.validatePiecePlacement(5, -0.01, 0.375).status());
        assertEquals(PlacementResult.Status.OUT_OF_BOUNDS, board.validatePiecePlacement(5, 0.375, 1.01).status());
        assertEquals(PlacementResult.Status.OUT_OF_BOUNDS, board.validatePiecePlacement(5, Double.NaN, 0.375).status());
        assertEquals(
                PlacementResult.Status.OUT_OF_BOUNDS,
                board.validatePiecePlacement(5, Double.POSITIVE_INFINITY, 0.375).status());

        // Thả lệch quá ngưỡng (0.27 nằm ngoài [0.2875, 0.4625]) -> NOT_MATCHED và cập nhật tọa độ mảnh
        PlacementResult miss = board.validatePiecePlacement(5, 0.27, 0.375);
        assertEquals(PlacementResult.Status.NOT_MATCHED, miss.status());
        assertFalse(board.isPieceLocked(5));
        assertEquals(0.27, board.getPieceStateSnapshot(5).getX(), 1e-9);
        assertEquals(0.375, board.getPieceStateSnapshot(5).getY(), 1e-9);

        // Thả đúng biên ngưỡng dung sai (0.4625, 0.2875) -> LOCKED và hút về đúng tâm (0.375, 0.375)
        PlacementResult hit = board.validatePiecePlacement(5, 0.4625, 0.2875);
        assertEquals(PlacementResult.Status.LOCKED, hit.status());
        assertTrue(board.isPieceLocked(5));
        assertEquals(0.375, board.getPieceStateSnapshot(5).getX(), 1e-9);
        assertEquals(0.375, board.getPieceStateSnapshot(5).getY(), 1e-9);

        // Kiểm tra snapshot tách biệt: sửa snapshot không ảnh hưởng trạng thái thật
        List<PieceRuntimeState> loose = board.getLoosePiecesSnapshot();
        List<PieceRuntimeState> locked = board.getLockedPiecesSnapshot();
        assertEquals(1, locked.size());
        assertEquals(15, loose.size());
        PieceRuntimeState looseCopy = loose.get(0);
        double realXBefore = board.getPieceStateSnapshot(looseCopy.getPieceId()).getX();
        looseCopy.updatePosition(0.11, 0.22);
        assertEquals(realXBefore, board.getPieceStateSnapshot(looseCopy.getPieceId()).getX(), 1e-9);
    }

    @Test
    void gameRoomState_isolatesValidationBetweenTwoPlayersAndDetectsWinner() {
        PuzzleDefinition def = generateDefinition(DifficultyLevel.HARD, 777L); // 6x6 = 36 mảnh
        GameRoomState room = new GameRoomState(
                "room_99", "match_99", def,
                "usr_a", "Alice",
                "usr_b", "Bob",
                1_765_632_000_000L,
                0.35
        );

        assertEquals(Optional.empty(), room.findWinnerId());

        // Người chơi không thuộc phòng -> ném IllegalArgumentException
        assertThrows(IllegalArgumentException.class, () -> room.validatePiecePlacement("stranger", 0, 0, 0));

        // Alice giải xong toàn bộ 36 mảnh bằng tọa độ chuẩn hóa
        int cols = def.getGridCols();
        int rows = def.getGridRows();
        for (int pieceId = 0; pieceId < def.getTotalPieces(); pieceId++) {
            PuzzlePiece target = def.getPiece(pieceId);
            double x = (target.targetCol() + 0.5) / cols;
            double y = (target.targetRow() + 0.5) / rows;

            PlacementResult res = room.validatePiecePlacement("usr_a", pieceId, x, y);
            if (pieceId < def.getTotalPieces() - 1) {
                assertEquals(PlacementResult.Status.LOCKED, res.status());
                assertEquals(Optional.empty(), room.findWinnerId());
            } else {
                assertEquals(PlacementResult.Status.COMPLETED, res.status());
            }
        }

        // Alice thắng, còn bàn của Bob vẫn ở 0/36 chưa hề bị ảnh hưởng
        assertEquals(Optional.of("usr_a"), room.findWinnerId());
        assertTrue(room.getPlayer1Board().isCompleted());
        assertFalse(room.getPlayer2Board().isCompleted());
        assertEquals(0, room.getPlayer2Board().getLockedCount());
    }

    @Test
    void constructor_rejectsInvalidSnapToleranceRatio() {
        PuzzleDefinition def = generateDefinition(DifficultyLevel.EASY, 1L);
        assertThrows(IllegalArgumentException.class, () -> new PlayerBoardState("p1", "A", def, -0.1));
        assertThrows(IllegalArgumentException.class, () -> new PlayerBoardState("p1", "A", def, 0.51));
        assertThrows(IllegalArgumentException.class, () -> new PlayerBoardState("p1", "A", def, Double.NaN));
    }
}

