package ltm.backend;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertNotNull;
import static org.junit.jupiter.api.Assertions.assertTrue;

import java.io.BufferedInputStream;
import java.io.BufferedOutputStream;
import java.io.DataInputStream;
import java.io.DataOutputStream;
import java.io.IOException;
import java.net.Socket;
import java.util.List;
import java.util.concurrent.TimeUnit;

import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.context.SpringBootTest;

import ltm.backend.lobby.LobbyService;
import ltm.backend.network.protocol.MessageType;
import ltm.backend.network.protocol.Packet;
import ltm.backend.network.protocol.PacketCodec;
import ltm.backend.network.protocol.ProtocolPayloads.ErrorRes;
import ltm.backend.network.protocol.ProtocolPayloads.LoginRes;
import ltm.backend.network.protocol.ProtocolPayloads.MatchListSync;
import ltm.backend.network.protocol.ProtocolPayloads.PlayerInfo;
import ltm.backend.network.protocol.ProtocolPayloads.PlayerListSync;
import ltm.backend.network.session.UserStatus;
import tools.jackson.databind.ObjectMapper;

@SpringBootTest(properties = "jigsaw.tcp.port=0")
class LoginAndLobbyTcpIntegrationTest {

    @Autowired
    private TcpServerRunner tcpServerRunner;

    @Autowired
    private LobbyService lobbyService;

    @Autowired
    private ObjectMapper objectMapper;

    private TestClient connectClient() throws Exception {
        assertTrue(tcpServerRunner.awaitReady(5, TimeUnit.SECONDS), "TCP server failed to become ready");
        int port = tcpServerRunner.getBoundPort();
        assertTrue(port > 0);
        return new TestClient(port, objectMapper);
    }

    @Test
    void testUnauthenticatedGuardAndInvalidNicknameKeepSocketOpen() throws Exception {
        try (TestClient client = connectClient()) {
            // Unauthenticated invite must be rejected with UNAUTHORIZED
            client.sendJson(MessageType.INVITE_REQ, "{\"targetPlayerId\":\"usr_12345678\"}");
            ErrorRes unauth = client.readPayload(MessageType.ERROR_RES, ErrorRes.class);
            assertEquals("UNAUTHORIZED", unauth.code());
            assertEquals(5, unauth.refMessageType());

            // Invalid nicknames must return LOGIN_RES(false) + ERROR_RES(INVALID_NICKNAME) and keep socket open
            for (String bad : List.of("", "   ", "ab", "a".repeat(21), "bad@name")) {
                client.sendJson(MessageType.LOGIN_REQ, "{\"nickname\":\"" + bad + "\",\"role\":\"PLAYER\"}");
                LoginRes res = client.readPayload(MessageType.LOGIN_RES, LoginRes.class);
                assertFalse(res.success());
                ErrorRes err = client.readPayload(MessageType.ERROR_RES, ErrorRes.class);
                assertEquals("INVALID_NICKNAME", err.code());
                assertEquals(1, err.refMessageType());
            }

            // Same socket can still log in successfully afterwards
            client.sendJson(MessageType.LOGIN_REQ, "{\"nickname\":\"Valid_User1\"}");
            LoginRes ok = client.readPayload(MessageType.LOGIN_RES, LoginRes.class);
            assertTrue(ok.success());
            assertEquals("Valid_User1", ok.nickname());
            assertEquals("PLAYER", ok.role());
            assertNotNull(ok.playerId());

            PlayerListSync players = client.readPayload(MessageType.PLAYER_LIST_SYNC, PlayerListSync.class);
            assertEquals(1, players.players().size());
            assertEquals("Valid_User1", players.players().getFirst().nickname());

            MatchListSync matches = client.readPayload(MessageType.MATCH_LIST_SYNC, MatchListSync.class);
            assertTrue(matches.matches().isEmpty());
        }
    }

    @Test
    void testDuplicateNicknameAndRealtimeLobbyBroadcasts() throws Exception {
        try (TestClient alice = connectClient()) {
            alice.sendJson(MessageType.LOGIN_REQ, "{\"nickname\":\"Alice\",\"role\":\"PLAYER\"}");
            LoginRes aliceRes = alice.readPayload(MessageType.LOGIN_RES, LoginRes.class);
            assertTrue(aliceRes.success());
            alice.readPayload(MessageType.PLAYER_LIST_SYNC, PlayerListSync.class);
            alice.readPayload(MessageType.MATCH_LIST_SYNC, MatchListSync.class);

            // Case-insensitive duplicate nickname rejected
            try (TestClient dup = connectClient()) {
                dup.sendJson(MessageType.LOGIN_REQ, "{\"nickname\":\"alice\",\"role\":\"PLAYER\"}");
                LoginRes dupRes = dup.readPayload(MessageType.LOGIN_RES, LoginRes.class);
                assertFalse(dupRes.success());
                ErrorRes dupErr = dup.readPayload(MessageType.ERROR_RES, ErrorRes.class);
                assertEquals("NICKNAME_TAKEN", dupErr.code());
            }

            // Bob logs in -> Alice automatically receives updated PLAYER_LIST_SYNC
            TestClient bob = connectClient();
            String bobId;
            try {
                bob.sendJson(MessageType.LOGIN_REQ, "{\"nickname\":\"Bob\",\"role\":\"PLAYER\"}");
                LoginRes bobRes = bob.readPayload(MessageType.LOGIN_RES, LoginRes.class);
                assertTrue(bobRes.success());
                bobId = bobRes.playerId();
                bob.readPayload(MessageType.PLAYER_LIST_SYNC, PlayerListSync.class);
                bob.readPayload(MessageType.MATCH_LIST_SYNC, MatchListSync.class);

                PlayerListSync afterBobJoin = alice.readPayload(MessageType.PLAYER_LIST_SYNC, PlayerListSync.class);
                assertEquals(List.of("Alice", "Bob"),
                        afterBobJoin.players().stream().map(PlayerInfo::nickname).toList());

                // Status update broadcasts to lobby
                assertTrue(lobbyService.updateUserStatusAndBroadcast(bobId, UserStatus.INVITING));
                PlayerListSync afterStatus = alice.readPayload(MessageType.PLAYER_LIST_SYNC, PlayerListSync.class);
                assertEquals("INVITING", afterStatus.players().stream()
                        .filter(p -> p.nickname().equals("Bob"))
                        .findFirst()
                        .orElseThrow()
                        .status());
                bob.readPayload(MessageType.PLAYER_LIST_SYNC, PlayerListSync.class);

                // Spectator joins -> receives lists, not added to PLAYER_LIST_SYNC
                try (TestClient viewer = connectClient()) {
                    viewer.sendJson(MessageType.LOGIN_REQ, "{\"nickname\":\"Viewer\",\"role\":\"SPECTATOR\"}");
                    LoginRes viewerRes = viewer.readPayload(MessageType.LOGIN_RES, LoginRes.class);
                    assertTrue(viewerRes.success());
                    assertEquals("SPECTATOR", viewerRes.role());

                    PlayerListSync viewerPlayers = viewer.readPayload(MessageType.PLAYER_LIST_SYNC, PlayerListSync.class);
                    assertFalse(viewerPlayers.players().stream().anyMatch(p -> p.nickname().equals("Viewer")));
                    assertTrue(viewer.readPayload(MessageType.MATCH_LIST_SYNC, MatchListSync.class).matches().isEmpty());
                }
            } finally {
                bob.close();
            }

            // Abrupt disconnect of Bob broadcasts removal to Alice and frees nickname "Bob"
            PlayerListSync afterBobLeave = alice.readPayload(MessageType.PLAYER_LIST_SYNC, PlayerListSync.class);
            assertEquals(List.of("Alice"),
                    afterBobLeave.players().stream().map(PlayerInfo::nickname).toList());

            try (TestClient bobAgain = connectClient()) {
                bobAgain.sendJson(MessageType.LOGIN_REQ, "{\"nickname\":\"Bob\"}");
                assertTrue(bobAgain.readPayload(MessageType.LOGIN_RES, LoginRes.class).success());
                alice.readPayload(MessageType.PLAYER_LIST_SYNC, PlayerListSync.class);
            }
        }
    }

    private static final class TestClient implements AutoCloseable {
        private final Socket socket;
        private final DataInputStream in;
        private final DataOutputStream out;
        private final ObjectMapper objectMapper;

        TestClient(int port, ObjectMapper objectMapper) throws IOException {
            this.socket = new Socket("127.0.0.1", port);
            this.socket.setSoTimeout(3000);
            this.in = new DataInputStream(new BufferedInputStream(socket.getInputStream()));
            this.out = new DataOutputStream(new BufferedOutputStream(socket.getOutputStream()));
            this.objectMapper = objectMapper;
        }

        void sendJson(byte type, String json) throws IOException {
            PacketCodec.encodeJson(out, type, json);
        }

        <T> T readPayload(byte expectedType, Class<T> clazz) throws IOException {
            Packet packet = PacketCodec.decode(in);
            assertEquals(expectedType, packet.type(),
                    () -> String.format("Expected 0x%02X but got 0x%02X (%s)",
                            Byte.toUnsignedInt(expectedType),
                            Byte.toUnsignedInt(packet.type()),
                            packet.payloadAsUtf8()));
            return objectMapper.readValue(packet.payload(), clazz);
        }

        @Override
        public void close() throws IOException {
            socket.close();
        }
    }
}
