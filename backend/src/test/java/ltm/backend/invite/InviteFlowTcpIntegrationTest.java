package ltm.backend.invite;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertNotNull;
import static org.junit.jupiter.api.Assertions.assertTrue;

import java.io.BufferedInputStream;
import java.io.BufferedOutputStream;
import java.io.DataInputStream;
import java.io.DataOutputStream;
import java.io.IOException;
import java.net.Socket;
import java.util.List;
import java.util.Map;
import java.util.concurrent.CountDownLatch;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;
import java.util.concurrent.Future;
import java.util.concurrent.TimeUnit;
import java.util.concurrent.atomic.AtomicInteger;

import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.context.SpringBootTest;

import ltm.backend.TcpServerRunner;
import ltm.backend.network.protocol.MessageType;
import ltm.backend.network.protocol.Packet;
import ltm.backend.network.protocol.PacketCodec;
import ltm.backend.network.protocol.ProtocolPayloads.ErrorRes;
import ltm.backend.network.protocol.ProtocolPayloads.InviteCancelled;
import ltm.backend.network.protocol.ProtocolPayloads.InviteNotify;
import ltm.backend.network.protocol.ProtocolPayloads.LoginRes;
import ltm.backend.network.protocol.ProtocolPayloads.MatchListSync;
import ltm.backend.network.protocol.ProtocolPayloads.PlayerInfo;
import ltm.backend.network.protocol.ProtocolPayloads.PlayerListSync;
import ltm.backend.network.protocol.ProtocolPayloads.RoomJoined;
import ltm.backend.network.session.SessionManager;
import ltm.backend.network.session.UserStatus;
import tools.jackson.databind.ObjectMapper;

@SpringBootTest(properties = {"jigsaw.tcp.port=0", "jigsaw.invite.timeout-ms=5000"})
class InviteFlowTcpIntegrationTest {

    @Autowired
    private TcpServerRunner tcpServerRunner;

    @Autowired
    private SessionManager sessionManager;

    @Autowired
    private ObjectMapper objectMapper;

    private TestClient loginPlayer(String nickname) throws Exception {
        assertTrue(tcpServerRunner.awaitReady(5, TimeUnit.SECONDS), "TCP server failed to start");
        TestClient client = new TestClient(tcpServerRunner.getBoundPort(), objectMapper);
        client.sendJson(MessageType.LOGIN_REQ, "{\"nickname\":\"" + nickname + "\",\"role\":\"PLAYER\"}");
        LoginRes res = client.readNextOfType(MessageType.LOGIN_RES, LoginRes.class);
        assertTrue(res.success());
        client.playerId = res.playerId();
        client.nickname = res.nickname();
        client.readNextOfType(MessageType.PLAYER_LIST_SYNC, PlayerListSync.class);
        client.readNextOfType(MessageType.MATCH_LIST_SYNC, MatchListSync.class);
        return client;
    }

    @Test
    void testConcurrentInvitesOnlyOneSucceeds() throws Exception {
        try (TestClient a = loginPlayer("race_a");
             TestClient b = loginPlayer("race_b");
             TestClient c = loginPlayer("race_c");
             ExecutorService pool = Executors.newFixedThreadPool(2)) {

            CountDownLatch gate = new CountDownLatch(1);
            AtomicInteger busyErrors = new AtomicInteger();

            Future<Boolean> fa = pool.submit(() -> tryInviteRace(a, c.playerId, gate, busyErrors));
            Future<Boolean> fb = pool.submit(() -> tryInviteRace(b, c.playerId, gate, busyErrors));
            gate.countDown();

            InviteNotify notify = c.readNextOfType(MessageType.INVITE_NOTIFY, InviteNotify.class);
            assertNotNull(notify.inviteId());
            assertTrue(fa.get() && fb.get());
            assertEquals(1, busyErrors.get(), "Exactly one challenger must receive TARGET_BUSY");

            // Cleanup via cancel from whichever challenger succeeded
            TestClient winner = notify.fromPlayerId().equals(a.playerId) ? a : b;
            winner.sendJson(MessageType.INVITE_CANCEL_REQ, "{\"targetPlayerId\":\"" + c.playerId + "\"}");
            InviteCancelled cancelled = c.readNextOfType(MessageType.INVITE_CANCELLED, InviteCancelled.class);
            assertEquals("CANCELLED", cancelled.reason());
        }
    }

    private boolean tryInviteRace(TestClient sender, String targetId, CountDownLatch gate, AtomicInteger busyErrors)
            throws Exception {
        gate.await();
        sender.sendJson(MessageType.INVITE_REQ, "{\"targetPlayerId\":\"" + targetId + "\"}");
        long deadline = System.currentTimeMillis() + 1500;
        while (System.currentTimeMillis() < deadline) {
            Packet p = sender.readPacketWithTimeout(250);
            if (p == null) {
                // No ERROR_RES arrived -> this challenger won the race
                return true;
            }
            if (p.type() == MessageType.ERROR_RES) {
                ErrorRes err = objectMapper.readValue(p.payload(), ErrorRes.class);
                assertEquals("TARGET_BUSY", err.code());
                busyErrors.incrementAndGet();
                return true;
            }
        }
        return true;
    }

    @Test
    void testValidationEdgeCasesCancelAndDecline() throws Exception {
        try (TestClient alice = loginPlayer("val_alice");
             TestClient bob = loginPlayer("val_bob")) {

            // Self invite rejected
            alice.sendJson(MessageType.INVITE_REQ, "{\"targetPlayerId\":\"" + alice.playerId + "\"}");
            assertEquals("INVALID_PACKET", alice.readNextOfType(MessageType.ERROR_RES, ErrorRes.class).code());

            // Offline target rejected
            alice.sendJson(MessageType.INVITE_REQ, "{\"targetPlayerId\":\"usr_missing1\"}");
            assertEquals("TARGET_OFFLINE", alice.readNextOfType(MessageType.ERROR_RES, ErrorRes.class).code());

            // Send valid invite -> Alice tries to send second invite -> INVITE_ALREADY_PENDING
            alice.sendJson(MessageType.INVITE_REQ, "{\"targetPlayerId\":\"" + bob.playerId + "\"}");
            InviteNotify notify = bob.readNextOfType(MessageType.INVITE_NOTIFY, InviteNotify.class);
            assertEquals(alice.playerId, notify.fromPlayerId());
            assertEquals("val_alice", notify.fromNickname());

            alice.sendJson(MessageType.INVITE_REQ, "{\"targetPlayerId\":\"" + bob.playerId + "\"}");
            assertEquals("INVITE_ALREADY_PENDING", alice.readNextOfType(MessageType.ERROR_RES, ErrorRes.class).code());

            // Recipient trying to cancel -> UNAUTHORIZED
            bob.sendJson(MessageType.INVITE_CANCEL_REQ, "{\"inviteId\":\"" + notify.inviteId() + "\"}");
            assertEquals("UNAUTHORIZED", bob.readNextOfType(MessageType.ERROR_RES, ErrorRes.class).code());

            // Sender cancels -> target receives INVITE_CANCELLED(CANCELLED), both return to IDLE
            alice.sendJson(MessageType.INVITE_CANCEL_REQ, "{\"targetPlayerId\":\"" + bob.playerId + "\"}");
            assertEquals("CANCELLED", bob.readNextOfType(MessageType.INVITE_CANCELLED, InviteCancelled.class).reason());
            assertEquals("CANCELLED", alice.readNextOfType(MessageType.INVITE_CANCELLED, InviteCancelled.class).reason());
            assertStatusesEventually(alice, Map.of("val_alice", "IDLE", "val_bob", "IDLE"));

            // Replying to cancelled invite -> INVITE_EXPIRED
            bob.sendJson(MessageType.INVITE_REPLY,
                    "{\"inviteId\":\"" + notify.inviteId() + "\",\"accepted\":true}");
            assertEquals("INVITE_EXPIRED", bob.readNextOfType(MessageType.ERROR_RES, ErrorRes.class).code());

            // Decline flow
            alice.sendJson(MessageType.INVITE_REQ, "{\"targetPlayerId\":\"" + bob.playerId + "\"}");
            InviteNotify notify2 = bob.readNextOfType(MessageType.INVITE_NOTIFY, InviteNotify.class);
            bob.sendJson(MessageType.INVITE_REPLY,
                    "{\"inviteId\":\"" + notify2.inviteId() + "\",\"accepted\":false}");
            assertEquals("DECLINED", alice.readNextOfType(MessageType.INVITE_CANCELLED, InviteCancelled.class).reason());
            assertStatusesEventually(alice, Map.of("val_alice", "IDLE", "val_bob", "IDLE"));
        }
    }

    @Test
    void testAcceptJoinsRoomAndSyncsLobby() throws Exception {
        try (TestClient alice = loginPlayer("acc_alice");
             TestClient bob = loginPlayer("acc_bob");
             TestClient observer = loginPlayer("acc_obs")) {

            alice.sendJson(MessageType.INVITE_REQ, "{\"targetPlayerId\":\"" + bob.playerId + "\"}");
            InviteNotify notify = bob.readNextOfType(MessageType.INVITE_NOTIFY, InviteNotify.class);
            assertEquals(alice.playerId, notify.fromPlayerId());

            bob.sendJson(MessageType.INVITE_REPLY,
                    "{\"inviteId\":\"" + notify.inviteId() + "\",\"accepted\":true}");

            RoomJoined aliceJoined = alice.readNextOfType(MessageType.ROOM_JOINED, RoomJoined.class);
            RoomJoined bobJoined = bob.readNextOfType(MessageType.ROOM_JOINED, RoomJoined.class);
            assertEquals(aliceJoined.roomId(), bobJoined.roomId());
            assertEquals(aliceJoined.matchId(), bobJoined.matchId());
            assertEquals(2, aliceJoined.players().size());
            assertEquals(aliceJoined.roomId(), sessionManager.getSessionByUserId(alice.playerId).getCurrentRoomId());
            assertEquals(bobJoined.roomId(), sessionManager.getSessionByUserId(bob.playerId).getCurrentRoomId());
            assertEquals(UserStatus.IN_MATCH, sessionManager.getSessionByUserId(alice.playerId).getStatus());
            assertEquals(UserStatus.IN_MATCH, sessionManager.getSessionByUserId(bob.playerId).getStatus());

            assertStatusEventually(observer, "acc_alice", "IN_MATCH");
            assertNotNull(observer.readNextOfType(MessageType.MATCH_LIST_SYNC, MatchListSync.class).matches());
        }
    }

    @Test
    void testDisconnectWhileInvitingNotifiesPartnerAndResetsIdle() throws Exception {
        try (TestClient bob = loginPlayer("disc_bob")) {
            TestClient alice = loginPlayer("disc_alice");
            try {
                alice.sendJson(MessageType.INVITE_REQ, "{\"targetPlayerId\":\"" + bob.playerId + "\"}");
                bob.readNextOfType(MessageType.INVITE_NOTIFY, InviteNotify.class);
            } finally {
                alice.close();
            }

            InviteCancelled cancelled = bob.readNextOfType(MessageType.INVITE_CANCELLED, InviteCancelled.class);
            assertEquals("DISCONNECTED", cancelled.reason());
            assertStatusEventually(bob, "disc_bob", "IDLE");
        }
    }

    private void assertStatusesEventually(TestClient client, Map<String, String> expected) throws IOException {
        for (int i = 0; i < 15; i++) {
            PlayerListSync sync = client.readNextOfType(MessageType.PLAYER_LIST_SYNC, PlayerListSync.class);
            boolean allMatch = expected.entrySet().stream().allMatch(entry ->
                    sync.players().stream()
                            .filter(p -> p.nickname().equals(entry.getKey()))
                            .map(PlayerInfo::status)
                            .findFirst()
                            .map(entry.getValue()::equals)
                            .orElse(false));
            if (allMatch) {
                return;
            }
        }
        throw new AssertionError("Did not observe expected statuses: " + expected);
    }

    private void assertStatusEventually(TestClient client, String nickname, String expectedStatus) throws IOException {
        assertStatusesEventually(client, Map.of(nickname, expectedStatus));
    }

    static final class TestClient implements AutoCloseable {
        final Socket socket;
        final DataInputStream in;
        final DataOutputStream out;
        final ObjectMapper objectMapper;
        String playerId;
        String nickname;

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

        <T> T readNextOfType(byte expectedType, Class<T> clazz) throws IOException {
            for (int i = 0; i < 20; i++) {
                Packet p = PacketCodec.decode(in);
                if (p.type() == expectedType) {
                    return objectMapper.readValue(p.payload(), clazz);
                }
            }
            throw new AssertionError(String.format("Did not receive packet type 0x%02X",
                    Byte.toUnsignedInt(expectedType)));
        }

        Packet readPacketWithTimeout(int timeoutMs) throws IOException {
            int oldTimeout = socket.getSoTimeout();
            try {
                socket.setSoTimeout(timeoutMs);
                return PacketCodec.decode(in);
            } catch (java.net.SocketTimeoutException e) {
                return null;
            } finally {
                socket.setSoTimeout(oldTimeout);
            }
        }

        @Override
        public void close() throws IOException {
            socket.close();
        }
    }
}
