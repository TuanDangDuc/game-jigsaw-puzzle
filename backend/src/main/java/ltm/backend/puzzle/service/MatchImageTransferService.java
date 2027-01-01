package ltm.backend.puzzle.service;

import java.io.IOException;
import java.util.Objects;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;
import java.util.concurrent.atomic.AtomicInteger;

import org.springframework.beans.factory.ObjectProvider;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.stereotype.Service;

import jakarta.annotation.PreDestroy;

import ltm.backend.lobby.LobbyService;
import ltm.backend.network.handler.PacketSender;
import ltm.backend.network.protocol.ErrorCode;
import ltm.backend.network.protocol.ImageChunkCodec;
import ltm.backend.network.protocol.MessageType;
import ltm.backend.network.protocol.ProtocolPayloads.BoardStateSync;
import ltm.backend.network.protocol.ProtocolPayloads.ClientReadyReq;
import ltm.backend.network.protocol.ProtocolPayloads.GameStart;
import ltm.backend.network.protocol.ProtocolPayloads.ImageChunkReq;
import ltm.backend.network.session.ClientSession;
import ltm.backend.network.session.SessionManager;
import ltm.backend.network.session.UserRole;
import ltm.backend.puzzle.model.DifficultyLevel;
import ltm.backend.puzzle.model.GameRoomState;
import ltm.backend.puzzle.model.PuzzleDefinition;
import ltm.backend.puzzle.model.PuzzleImage;

/**
 * Điều phối truyền tải dữ liệu ảnh đề bài theo chunk nhị phân (0x09 -> 0x0B, hỗ trợ 0x0A retry)
 * và cơ chế barrier 0x18 CLIENT_READY (chỉ bắt đầu trận đấu khi cả 2 Client sẵn sàng).
 */
@Service
public class MatchImageTransferService {
    private static final int REF_IMAGE_CHUNK_REQ = Byte.toUnsignedInt(MessageType.IMAGE_CHUNK_REQ);
    private static final int REF_CLIENT_READY = Byte.toUnsignedInt(MessageType.CLIENT_READY);

    private final GameRoomManager gameRoomManager;
    private final SessionManager sessionManager;
    private final PacketSender packetSender;
    private final LobbyService lobbyService;
    private final ObjectProvider<MatchLifecycleListener> lifecycleListeners;
    private final DifficultyLevel defaultDifficulty;
    private final AtomicInteger streamThreadSeq = new AtomicInteger();
    private final ExecutorService imageStreamExecutor = Executors.newCachedThreadPool(runnable -> {
        Thread thread = new Thread(runnable, "img-stream-" + streamThreadSeq.incrementAndGet());
        thread.setDaemon(true);
        return thread;
    });

    public MatchImageTransferService(
            GameRoomManager gameRoomManager,
            SessionManager sessionManager,
            PacketSender packetSender,
            LobbyService lobbyService,
            ObjectProvider<MatchLifecycleListener> lifecycleListeners,
            @Value("${jigsaw.puzzle.default-difficulty:EASY}") DifficultyLevel defaultDifficulty
    ) {
        this.gameRoomManager = Objects.requireNonNull(gameRoomManager, "gameRoomManager must not be null");
        this.sessionManager = Objects.requireNonNull(sessionManager, "sessionManager must not be null");
        this.packetSender = Objects.requireNonNull(packetSender, "packetSender must not be null");
        this.lobbyService = Objects.requireNonNull(lobbyService, "lobbyService must not be null");
        this.lifecycleListeners = Objects.requireNonNull(lifecycleListeners, "lifecycleListeners must not be null");
        this.defaultDifficulty = Objects.requireNonNull(defaultDifficulty, "defaultDifficulty must not be null");
    }

    /**
     * Khởi tạo phòng ở trạng thái LOADING_IMAGE, gửi 0x09 GAME_START và đẩy tuần tự 0x0B IMAGE_CHUNK_DATA
     * song song trên Virtual Thread tới cả 2 người chơi.
     */
    public GameRoomState startMatchImageTransfer(
            String roomId,
            String matchId,
            ClientSession player1,
            ClientSession player2
    ) {
        GameRoomState room = gameRoomManager.createLoadingRoom(
                roomId,
                matchId,
                defaultDifficulty,
                player1.getUserId(),
                player1.getNickname(),
                player2.getUserId(),
                player2.getNickname()
        );
        startImageTransferForRoom(room, player1, player2);
        return room;
    }

    /**
     * Gửi 0x09 GAME_START và stream toàn bộ các chunk ảnh 0x0B cho 1 GameRoomState đã tạo.
     */
    public void startImageTransferForRoom(
            GameRoomState room,
            ClientSession player1,
            ClientSession player2
    ) {
        GameStart gameStart = buildGameStart(room);

        // Gửi GAME_START trước khi mở luồng stream chunk để bảo toàn thứ tự gói tin trên TCP
        safeSendJson(player1, MessageType.GAME_START, gameStart);
        safeSendJson(player2, MessageType.GAME_START, gameStart);

        PuzzleImage image = room.getPuzzleDefinition().image();
        streamAllChunksAsync(player1, room.getMatchId(), image);
        streamAllChunksAsync(player2, room.getMatchId(), image);
    }

    /**
     * Xử lý 0x0A IMAGE_CHUNK_REQ: gửi lại đúng chunk yêu cầu (dùng khi chunk hỏng CRC32 hoặc khán giả tải ảnh).
     */
    public void handleChunkRequest(ClientSession session, ImageChunkReq req) throws IOException {
        if (req == null || isBlank(req.matchId()) || req.chunkIndex() == null) {
            packetSender.sendError(
                    session,
                    ErrorCode.INVALID_PACKET,
                    "matchId and chunkIndex are required",
                    REF_IMAGE_CHUNK_REQ
            );
            return;
        }

        GameRoomState room = gameRoomManager.findByMatchId(req.matchId().trim()).orElse(null);
        if (room == null) {
            packetSender.sendError(
                    session,
                    ErrorCode.MATCH_NOT_FOUND,
                    "Match not found: " + req.matchId(),
                    REF_IMAGE_CHUNK_REQ
            );
            return;
        }

        String userId = session.getUserId();
        if (!room.isPlayer(userId) && !room.isSpectator(userId)) {
            packetSender.sendError(
                    session,
                    ErrorCode.UNAUTHORIZED,
                    "You are not a participant of this match",
                    REF_IMAGE_CHUNK_REQ
            );
            return;
        }

        PuzzleImage image = room.getPuzzleDefinition().image();
        int chunkIndex = req.chunkIndex();
        if (chunkIndex < 0 || chunkIndex >= image.totalChunks()) {
            packetSender.sendError(
                    session,
                    ErrorCode.INVALID_CHUNK,
                    "chunkIndex out of range: " + chunkIndex,
                    REF_IMAGE_CHUNK_REQ
            );
            return;
        }

        byte[] encodedChunk = ImageChunkCodec.encode(chunkIndex, image.getChunk(chunkIndex));
        session.sendPacket(MessageType.IMAGE_CHUNK_DATA, encodedChunk);
    }

    /**
     * Xử lý 0x18 CLIENT_READY: ghi nhận Client đã tải & cắt ảnh xong; chỉ mở trận khi đủ cả 2 người chơi.
     */
    public void handleClientReady(ClientSession session, ClientReadyReq req) throws IOException {
        if (req == null || isBlank(req.matchId())) {
            packetSender.sendError(
                    session,
                    ErrorCode.INVALID_PACKET,
                    "matchId is required",
                    REF_CLIENT_READY
            );
            return;
        }

        if (session.getRole() != UserRole.PLAYER) {
            packetSender.sendError(
                    session,
                    ErrorCode.UNAUTHORIZED,
                    "Only PLAYER can send CLIENT_READY",
                    REF_CLIENT_READY
            );
            return;
        }

        GameRoomState room = gameRoomManager.findByMatchId(req.matchId().trim()).orElse(null);
        if (room == null) {
            packetSender.sendError(
                    session,
                    ErrorCode.MATCH_NOT_FOUND,
                    "Match not found: " + req.matchId(),
                    REF_CLIENT_READY
            );
            return;
        }

        String playerId = session.getUserId();
        if (!room.isPlayer(playerId) || !room.getRoomId().equals(session.getCurrentRoomId())) {
            packetSender.sendError(
                    session,
                    ErrorCode.UNAUTHORIZED,
                    "Player does not belong to this match",
                    REF_CLIENT_READY
            );
            return;
        }

        long now = System.currentTimeMillis();
        boolean bothReady = room.markPlayerReady(playerId, now);
        if (!bothReady) {
            return;
        }

        BoardStateSync initialBoardSync = room.buildBoardStateSync(room.getActualStartTimeMillis());
        safeSendJson(sessionManager.getSessionByUserId(room.getPlayer1Id()), MessageType.BOARD_STATE_SYNC, initialBoardSync);
        safeSendJson(sessionManager.getSessionByUserId(room.getPlayer2Id()), MessageType.BOARD_STATE_SYNC, initialBoardSync);
        lobbyService.broadcastMatchList();

        lifecycleListeners.orderedStream().forEach(listener -> listener.onBothPlayersReady(room));
    }

    public GameStart buildGameStart(GameRoomState room) {
        PuzzleDefinition def = room.getPuzzleDefinition();
        PuzzleImage image = def.image();
        return new GameStart(
                room.getMatchId(),
                image.imageId(),
                def.getGridRows(),
                def.getGridCols(),
                def.getTotalPieces(),
                def.shuffledPieceIds(),
                image.totalBytes(),
                image.chunkSize(),
                image.totalChunks(),
                image.sha256Checksum(),
                room.getActualStartTimeMillis(),
                room.getDurationMs()
        );
    }

    private void streamAllChunksAsync(ClientSession session, String matchId, PuzzleImage image) {
        if (session == null || !session.isActive()) {
            return;
        }
        // Dùng platform daemon thread cho luồng đẩy chunk lớn (500KB-2MB) để tránh xung đột
        // poller read/write đồng thời trên cùng Socket khi Virtual Thread của TcpServerRunner đang đọc.
        imageStreamExecutor.execute(() -> {
            for (int chunkIndex = 0; chunkIndex < image.totalChunks(); chunkIndex++) {
                if (!session.isActive()) {
                    return;
                }
                byte[] chunkPayload = ImageChunkCodec.encode(chunkIndex, image.getChunk(chunkIndex));
                try {
                    session.sendPacket(MessageType.IMAGE_CHUNK_DATA, chunkPayload);
                } catch (IOException e) {
                    session.close();
                    return;
                }
            }
        });
    }

    @PreDestroy
    public void shutdown() {
        imageStreamExecutor.shutdownNow();
    }

    private void safeSendJson(ClientSession session, byte messageType, Object payload) {
        if (session == null || !session.isActive()) {
            return;
        }
        try {
            packetSender.sendJson(session, messageType, payload);
        } catch (IOException e) {
            session.close();
        }
    }

    private static boolean isBlank(String value) {
        return value == null || value.isBlank();
    }
}
