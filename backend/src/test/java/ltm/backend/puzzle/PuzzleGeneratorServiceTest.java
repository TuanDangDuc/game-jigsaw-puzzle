package ltm.backend.puzzle;

import static org.junit.jupiter.api.Assertions.*;

import java.io.IOException;
import java.util.ArrayList;
import java.util.HashSet;
import java.util.List;
import java.util.Map;

import org.junit.jupiter.api.Test;

import ltm.backend.puzzle.model.DifficultyLevel;
import ltm.backend.puzzle.model.GameRoomState;
import ltm.backend.puzzle.model.PieceRuntimeState;
import ltm.backend.puzzle.model.PlayerBoardState;
import ltm.backend.puzzle.model.PuzzleDefinition;
import ltm.backend.puzzle.model.PuzzleImage;
import ltm.backend.puzzle.model.PuzzlePiece;
import ltm.backend.puzzle.service.GameRoomManager;
import ltm.backend.puzzle.service.PuzzleGeneratorService;
import ltm.backend.puzzle.service.PuzzleImageCatalog;

class PuzzleGeneratorServiceTest {

    private PuzzleImage dummyImage() {
        byte[] fakeBytes = new byte[70_000];
        return new PuzzleImage(
                "img_test_01",
                "img_test_01.jpg",
                fakeBytes,
                fakeBytes.length,
                32768,
                3,
                "a".repeat(64),
                1024,
                1024
        );
    }

    @Test
    void generate_createsExactGridPiecesForAllDifficultyLevels() {
        PuzzleGeneratorService generator = new PuzzleGeneratorService(null);
        PuzzleImage img = dummyImage();

        for (DifficultyLevel level : DifficultyLevel.values()) {
            PuzzleDefinition def = generator.generate(img, level, 42L);

            int rows = level.getRows();
            int cols = level.getCols();
            int total = rows * cols;

            assertEquals(total, def.getTotalPieces());
            assertEquals(total, def.pieces().size());
            assertEquals(total, def.shuffledPieceIds().size());
            assertEquals(total, new HashSet<>(def.shuffledPieceIds()).size());

            for (int id = 0; id < total; id++) {
                PuzzlePiece piece = def.getPiece(id);
                assertEquals(id, piece.pieceId());
                assertEquals(id / cols, piece.targetRow());
                assertEquals(id % cols, piece.targetCol());
            }
        }
    }

    @Test
    void generate_sameSeedProducesIdenticalShuffleAndNeverMatchesOriginalOrder() {
        PuzzleGeneratorService generator = new PuzzleGeneratorService(null);
        PuzzleImage img = dummyImage();
        long roomSeed = 20261217L;

        PuzzleDefinition def1 = generator.generate(img, DifficultyLevel.EASY, roomSeed);
        PuzzleDefinition def2 = generator.generate(img, DifficultyLevel.EASY, roomSeed);
        PuzzleDefinition defOtherSeed = generator.generate(img, DifficultyLevel.EASY, roomSeed + 1);

        // Cùng seed luôn sinh bộ đề & mảng xáo trộn y hệt nhau
        assertEquals(def1.shuffledPieceIds(), def2.shuffledPieceIds());
        assertEquals(def1.getInitialIndexByPieceId(), def2.getInitialIndexByPieceId());

        // Đảm bảo mảng sau khi xáo trộn khác thứ tự gốc [0, 1, ..., N-1]
        List<Integer> original = new ArrayList<>();
        for (int i = 0; i < def1.getTotalPieces(); i++) {
            original.add(i);
        }
        assertNotEquals(original, def1.shuffledPieceIds());

        // Seed khác tạo thứ tự xáo trộn khác
        assertNotEquals(def1.shuffledPieceIds(), defOtherSeed.shuffledPieceIds());

        // Kiểm tra ánh xạ initialIndex khớp với shuffledPieceIds
        Map<Integer, Integer> initialMap = def1.getInitialIndexByPieceId();
        for (int idx = 0; idx < def1.shuffledPieceIds().size(); idx++) {
            int pieceId = def1.shuffledPieceIds().get(idx);
            assertEquals(idx, def1.getInitialIndexOf(pieceId));
            assertEquals(idx, initialMap.get(pieceId));
        }
    }

    @Test
    void gameRoomState_sharesSamePuzzleDefinitionAndIsolatesPlayerBoards() {
        PuzzleGeneratorService generator = new PuzzleGeneratorService(null);
        PuzzleDefinition definition = generator.generate(dummyImage(), DifficultyLevel.MEDIUM, 99999L);

        GameRoomManager roomManager = new GameRoomManager(generator, 0.35);
        long startTime = 1_765_632_000_000L;

        GameRoomState room = roomManager.createRoomWithDefinition(
                "room_101", "match_01", definition,
                "usr_a", "Alice",
                "usr_b", "Bob",
                startTime
        );

        // Tra cứu theo cả roomId và matchId đều ra đúng 1 phòng cho Player A, Player B và Spectator
        GameRoomState lookupByRoom = roomManager.findByRoomId("room_101").orElseThrow();
        GameRoomState lookupByMatch = roomManager.findByMatchId("match_01").orElseThrow();
        assertSame(room, lookupByRoom);
        assertSame(room, lookupByMatch);

        PlayerBoardState boardA = room.getBoardOf("usr_a");
        PlayerBoardState boardB = room.getBoardOf("usr_b");
        assertNotNull(boardA);
        assertNotNull(boardB);
        assertSame(definition, boardA.getDefinition());
        assertSame(definition, boardB.getDefinition());

        // Vị trí khởi đầu của mọi mảnh trên 2 bàn giống hệt nhau
        for (int pieceId = 0; pieceId < definition.getTotalPieces(); pieceId++) {
            PieceRuntimeState pA = boardA.getPieceStateSnapshot(pieceId);
            PieceRuntimeState pB = boardB.getPieceStateSnapshot(pieceId);
            assertEquals(pA.getInitialIndex(), pB.getInitialIndex());
            assertEquals(pA.getX(), pB.getX(), 1e-9);
            assertEquals(pA.getY(), pB.getY(), 1e-9);
            assertFalse(pA.isLocked());
            assertFalse(pB.isLocked());
        }

        // Player A kéo mảnh số 0 sang tọa độ mới -> KHÔNG làm thay đổi bàn của Player B
        double oldBx = boardB.getPieceStateSnapshot(0).getX();
        double oldBy = boardB.getPieceStateSnapshot(0).getY();
        boardA.updateDraggingPosition(0, 0.77, 0.88);

        assertEquals(0.77, boardA.getPieceStateSnapshot(0).getX(), 1e-9);
        assertEquals(0.88, boardA.getPieceStateSnapshot(0).getY(), 1e-9);
        assertEquals(oldBx, boardB.getPieceStateSnapshot(0).getX(), 1e-9);
        assertEquals(oldBy, boardB.getPieceStateSnapshot(0).getY(), 1e-9);

        // Khán giả vào xem sau nhận cùng PuzzleDefinition của phòng
        room.addSpectator("spec_1");
        room.addSpectator("usr_a"); // Player không bị thêm vào danh sách khán giả
        assertTrue(room.isSpectator("spec_1"));
        assertFalse(room.isSpectator("usr_a"));
        assertEquals(1, room.getSpectatorCount());

        // Thời gian còn lại của trận đấu
        assertEquals(DifficultyLevel.MEDIUM.getDefaultDurationMs() - 10_000L, room.getRemainingMs(startTime + 10_000L));
        assertEquals(0L, room.getRemainingMs(startTime + 999_999L));

        // Chống tạo trùng roomId hoặc matchId
        assertThrows(IllegalStateException.class, () -> roomManager.createRoomWithDefinition(
                "room_101", "match_other", definition, "usr_c", "C", "usr_d", "D", startTime));
        assertThrows(IllegalStateException.class, () -> roomManager.createRoomWithDefinition(
                "room_other", "match_01", definition, "usr_c", "C", "usr_d", "D", startTime));

        // Xóa phòng dọn sạch cả 2 map
        assertTrue(roomManager.removeRoom("room_101").isPresent());
        assertTrue(roomManager.findByRoomId("room_101").isEmpty());
        assertTrue(roomManager.findByMatchId("match_01").isEmpty());
        assertEquals(0, roomManager.getActiveRoomCount());
    }

    @Test
    void generate_integratesWithRealSampleImagesInResourcesPuzzles() throws IOException {
        PuzzleImageCatalog catalog = new PuzzleImageCatalog("classpath:puzzles/*", 32768, true);
        catalog.loadImages();

        assertFalse(catalog.getAllImages().isEmpty(), "Kho ảnh resources/puzzles/ phải có ít nhất 1 ảnh hợp lệ");

        PuzzleGeneratorService generator = new PuzzleGeneratorService(catalog);
        PuzzleDefinition def = generator.generate(DifficultyLevel.EASY, 12345L);

        assertNotNull(def.image());
        assertEquals(def.image().width(), def.image().height());
        assertEquals(64, def.image().sha256Checksum().length());
        assertEquals(DifficultyLevel.EASY.getTotalPieces(), def.pieces().size());
        assertEquals(DifficultyLevel.EASY.getTotalPieces(), def.shuffledPieceIds().size());
    }
}
