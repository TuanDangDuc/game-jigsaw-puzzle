package ltm.backend.puzzle.model;

import java.util.ArrayList;
import java.util.Collection;
import java.util.Collections;
import java.util.HashSet;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.Objects;
import java.util.Optional;
import java.util.Set;
import java.util.concurrent.ConcurrentHashMap;
import java.util.concurrent.locks.ReentrantLock;

import lombok.AccessLevel;
import lombok.Getter;
import ltm.backend.network.protocol.ProtocolPayloads.BoardStateSync;
import ltm.backend.network.protocol.ProtocolPayloads.LockedPieceInfo;
import ltm.backend.network.protocol.ProtocolPayloads.LoosePieceInfo;
import ltm.backend.network.protocol.ProtocolPayloads.PlayerBoardSnapshot;

/**
 * Trạng thái của 1 phòng đấu: lưu trữ bộ đề bất biến (PuzzleDefinition) dùng chung
 * cho Player A, Player B và toàn bộ Spectator, cùng 2 bàn chơi độc lập của 2 người chơi.
 */
@Getter
public class GameRoomState {

    public enum MatchPhase {
        LOADING_IMAGE,
        PLAYING,
        FINISHED
    }

    private final String roomId;
    private final String matchId;
    private final PuzzleDefinition puzzleDefinition;
    private final long startTimeMillis;
    private final long durationMs;

    private final String player1Id;
    private final String player2Id;

    private final ReentrantLock roomLock = new ReentrantLock();

    @Getter(AccessLevel.NONE)
    private final Set<String> readyPlayerIds = new HashSet<>();

    private volatile MatchPhase phase;
    private volatile long actualStartTimeMillis;

    // Giữ đúng thứ tự Player 1 -> Player 2
    private final Map<String, PlayerBoardState> playerBoards;
    private final Set<String> spectatorIds = ConcurrentHashMap.newKeySet();

    public GameRoomState(
            String roomId,
            String matchId,
            PuzzleDefinition puzzleDefinition,
            String player1Id, String player1Nickname,
            String player2Id, String player2Nickname,
            long startTimeMillis,
            double snapToleranceRatio
    ) {
        this.roomId = Objects.requireNonNull(roomId, "roomId must not be null");
        this.matchId = Objects.requireNonNull(matchId, "matchId must not be null");
        this.puzzleDefinition = Objects.requireNonNull(puzzleDefinition, "puzzleDefinition must not be null");
        this.player1Id = Objects.requireNonNull(player1Id, "player1Id must not be null");
        this.player2Id = Objects.requireNonNull(player2Id, "player2Id must not be null");
        if (player1Id.equals(player2Id)) {
            throw new IllegalArgumentException("player1Id and player2Id must be different: " + player1Id);
        }

        this.startTimeMillis = startTimeMillis;
        this.durationMs = puzzleDefinition.difficulty().getDefaultDurationMs();
        if (startTimeMillis > 0L) {
            this.phase = MatchPhase.PLAYING;
            this.actualStartTimeMillis = startTimeMillis;
        } else {
            this.phase = MatchPhase.LOADING_IMAGE;
            this.actualStartTimeMillis = 0L;
        }

        Map<String, PlayerBoardState> boards = new LinkedHashMap<>();
        boards.put(player1Id, new PlayerBoardState(player1Id, player1Nickname, puzzleDefinition, snapToleranceRatio));
        boards.put(player2Id, new PlayerBoardState(player2Id, player2Nickname, puzzleDefinition, snapToleranceRatio));
        this.playerBoards = Collections.unmodifiableMap(boards);
    }

    public long getStartTimeMillis() {
        return actualStartTimeMillis > 0L ? actualStartTimeMillis : startTimeMillis;
    }

    /**
     * Đánh dấu 1 người chơi đã tải ảnh, kiểm tra toàn vẹn & cắt mảnh xong (0x18 CLIENT_READY).
     * Trả về {@code true} đúng 1 lần duy nhất khi đủ cả 2 người chơi sẵn sàng và phòng chuyển sang PLAYING.
     */
    public boolean markPlayerReady(String playerId, long nowMillis) {
        roomLock.lock();
        try {
            if (!isPlayer(playerId)) {
                throw new IllegalArgumentException("Player is not in this room: " + playerId);
            }
            if (phase != MatchPhase.LOADING_IMAGE) {
                return false;
            }
            readyPlayerIds.add(playerId);
            if (readyPlayerIds.size() >= playerBoards.size()) {
                this.actualStartTimeMillis = nowMillis;
                this.phase = MatchPhase.PLAYING;
                return true;
            }
            return false;
        } finally {
            roomLock.unlock();
        }
    }

    public boolean isPlayerReady(String playerId) {
        roomLock.lock();
        try {
            return playerId != null && readyPlayerIds.contains(playerId);
        } finally {
            roomLock.unlock();
        }
    }

    public int getReadyPlayerCount() {
        roomLock.lock();
        try {
            return readyPlayerIds.size();
        } finally {
            roomLock.unlock();
        }
    }

    public PlayerBoardState getBoardOf(String playerId) {
        return playerId != null ? playerBoards.get(playerId) : null;
    }

    public PlayerBoardState getPlayer1Board() {
        return playerBoards.get(player1Id);
    }

    public PlayerBoardState getPlayer2Board() {
        return playerBoards.get(player2Id);
    }

    public Collection<PlayerBoardState> getAllBoards() {
        return playerBoards.values();
    }

    public boolean isPlayer(String userId) {
        return userId != null && playerBoards.containsKey(userId);
    }

    public boolean isSpectator(String userId) {
        return userId != null && spectatorIds.contains(userId);
    }

    public void addSpectator(String spectatorId) {
        if (spectatorId != null && !playerBoards.containsKey(spectatorId)) {
            spectatorIds.add(spectatorId);
        }
    }

    public void removeSpectator(String spectatorId) {
        if (spectatorId != null) {
            spectatorIds.remove(spectatorId);
        }
    }

    public int getSpectatorCount() {
        return spectatorIds.size();
    }

    public Set<String> getSpectatorIds() {
        return Collections.unmodifiableSet(spectatorIds);
    }

    public long getRemainingMs(long nowMillis) {
        if (phase == MatchPhase.LOADING_IMAGE) {
            return durationMs;
        }
        if (phase == MatchPhase.FINISHED) {
            return 0L;
        }
        long effectiveStart = getStartTimeMillis();
        long elapsed = Math.max(0L, nowMillis - effectiveStart);
        return Math.max(0L, durationMs - elapsed);
    }

    public BoardStateSync buildBoardStateSync(long nowMillis) {
        List<PlayerBoardSnapshot> snapshots = new ArrayList<>(playerBoards.size());
        for (PlayerBoardState board : playerBoards.values()) {
            List<LockedPieceInfo> locked = board.getLockedPiecesSnapshot().stream()
                    .map(state -> {
                        PuzzlePiece piece = puzzleDefinition.getPiece(state.getPieceId());
                        return new LockedPieceInfo(state.getPieceId(), piece.targetRow(), piece.targetCol());
                    })
                    .toList();
            List<LoosePieceInfo> loose = board.getLoosePiecesSnapshot().stream()
                    .map(state -> new LoosePieceInfo(state.getPieceId(), state.getX(), state.getY()))
                    .toList();
            snapshots.add(new PlayerBoardSnapshot(
                    board.getPlayerId(),
                    board.getNickname(),
                    board.isConnected(),
                    locked.size(),
                    locked,
                    loose
            ));
        }
        return new BoardStateSync(
                matchId,
                getRemainingMs(nowMillis),
                puzzleDefinition.getTotalPieces(),
                snapshots,
                nowMillis
        );
    }

    public PlacementResult validatePiecePlacement(String playerId, int pieceId, int droppedRow, int droppedCol) {
        PlayerBoardState board = requireBoardOf(playerId);
        return board.validatePiecePlacement(pieceId, droppedRow, droppedCol);
    }

    public PlacementResult validatePiecePlacement(
            String playerId,
            int pieceId,
            double normalizedX,
            double normalizedY
    ) {
        PlayerBoardState board = requireBoardOf(playerId);
        return board.validatePiecePlacement(pieceId, normalizedX, normalizedY);
    }

    public Optional<String> findWinnerId() {
        for (PlayerBoardState board : playerBoards.values()) {
            if (board.isCompleted()) {
                return Optional.of(board.getPlayerId());
            }
        }
        return Optional.empty();
    }

    private PlayerBoardState requireBoardOf(String playerId) {
        PlayerBoardState board = getBoardOf(playerId);
        if (board == null) {
            throw new IllegalArgumentException("Player is not in this room: " + playerId);
        }
        return board;
    }
}
