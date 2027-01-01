package ltm.backend.puzzle.service;

import java.util.Collection;
import java.util.Collections;
import java.util.Objects;
import java.util.Optional;
import java.util.concurrent.ConcurrentHashMap;

import org.springframework.beans.factory.annotation.Value;
import org.springframework.stereotype.Service;

import ltm.backend.puzzle.model.DifficultyLevel;
import ltm.backend.puzzle.model.GameRoomState;
import ltm.backend.puzzle.model.PuzzleDefinition;

/**
 * Quản lý tập trung các phòng đấu đang diễn ra trong bộ nhớ.
 * Đảm bảo Player A, Player B và các Spectator vào xem sau đều tra cứu và nhận cùng 1 GameRoomState.
 */
@Service
public class GameRoomManager {

    private final PuzzleGeneratorService puzzleGeneratorService;
    private final double snapToleranceRatio;

    private final ConcurrentHashMap<String, GameRoomState> roomsByRoomId = new ConcurrentHashMap<>();
    private final ConcurrentHashMap<String, GameRoomState> roomsByMatchId = new ConcurrentHashMap<>();

    public GameRoomManager(
            PuzzleGeneratorService puzzleGeneratorService,
            @Value("${jigsaw.puzzle.snap-tolerance-ratio:0.35}") double snapToleranceRatio
    ) {
        this.puzzleGeneratorService = Objects.requireNonNull(
                puzzleGeneratorService, "puzzleGeneratorService must not be null");
        this.snapToleranceRatio = snapToleranceRatio;
    }

    public GameRoomState createLoadingRoom(
            String roomId,
            String matchId,
            DifficultyLevel difficulty,
            String player1Id, String player1Nickname,
            String player2Id, String player2Nickname
    ) {
        PuzzleDefinition definition = puzzleGeneratorService.generate(difficulty);
        return createLoadingRoomWithDefinition(
                roomId, matchId, definition,
                player1Id, player1Nickname,
                player2Id, player2Nickname
        );
    }

    public GameRoomState createLoadingRoomWithDefinition(
            String roomId,
            String matchId,
            PuzzleDefinition definition,
            String player1Id, String player1Nickname,
            String player2Id, String player2Nickname
    ) {
        return createRoomWithDefinition(
                roomId, matchId, definition,
                player1Id, player1Nickname,
                player2Id, player2Nickname,
                0L
        );
    }

    public GameRoomState createRoom(
            String roomId,
            String matchId,
            DifficultyLevel difficulty,
            String player1Id, String player1Nickname,
            String player2Id, String player2Nickname
    ) {
        PuzzleDefinition definition = puzzleGeneratorService.generate(difficulty);
        return createRoomWithDefinition(
                roomId, matchId, definition,
                player1Id, player1Nickname,
                player2Id, player2Nickname,
                System.currentTimeMillis()
        );
    }

    public GameRoomState createRoomWithSeed(
            String roomId,
            String matchId,
            DifficultyLevel difficulty,
            long seed,
            String player1Id, String player1Nickname,
            String player2Id, String player2Nickname
    ) {
        PuzzleDefinition definition = puzzleGeneratorService.generate(difficulty, seed);
        return createRoomWithDefinition(
                roomId, matchId, definition,
                player1Id, player1Nickname,
                player2Id, player2Nickname,
                System.currentTimeMillis()
        );
    }

    public GameRoomState createRoomWithDefinition(
            String roomId,
            String matchId,
            PuzzleDefinition definition,
            String player1Id, String player1Nickname,
            String player2Id, String player2Nickname,
            long startTimeMillis
    ) {
        GameRoomState roomState = new GameRoomState(
                roomId, matchId, definition,
                player1Id, player1Nickname,
                player2Id, player2Nickname,
                startTimeMillis,
                snapToleranceRatio
        );

        GameRoomState existingByRoom = roomsByRoomId.putIfAbsent(roomId, roomState);
        if (existingByRoom != null) {
            throw new IllegalStateException("Room already exists: " + roomId);
        }

        GameRoomState existingByMatch = roomsByMatchId.putIfAbsent(matchId, roomState);
        if (existingByMatch != null) {
            roomsByRoomId.remove(roomId, roomState);
            throw new IllegalStateException("Match already exists: " + matchId);
        }

        return roomState;
    }

    public Optional<GameRoomState> findByRoomId(String roomId) {
        return roomId != null ? Optional.ofNullable(roomsByRoomId.get(roomId)) : Optional.empty();
    }

    public Optional<GameRoomState> findByMatchId(String matchId) {
        return matchId != null ? Optional.ofNullable(roomsByMatchId.get(matchId)) : Optional.empty();
    }

    public Collection<GameRoomState> getAllActiveRooms() {
        return Collections.unmodifiableCollection(roomsByRoomId.values());
    }

    public int getActiveRoomCount() {
        return roomsByRoomId.size();
    }

    public Optional<GameRoomState> removeRoom(String roomId) {
        if (roomId == null) {
            return Optional.empty();
        }
        GameRoomState removed = roomsByRoomId.remove(roomId);
        if (removed != null) {
            roomsByMatchId.remove(removed.getMatchId(), removed);
        }
        return Optional.ofNullable(removed);
    }
}
