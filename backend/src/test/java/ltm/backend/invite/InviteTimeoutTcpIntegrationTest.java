package ltm.backend.invite;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertTrue;

import java.util.concurrent.TimeUnit;

import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.context.SpringBootTest;

import ltm.backend.TcpServerRunner;
import ltm.backend.invite.InviteFlowTcpIntegrationTest.TestClient;
import ltm.backend.network.protocol.MessageType;
import ltm.backend.network.protocol.ProtocolPayloads.ErrorRes;
import ltm.backend.network.protocol.ProtocolPayloads.InviteCancelled;
import ltm.backend.network.protocol.ProtocolPayloads.InviteNotify;
import ltm.backend.network.protocol.ProtocolPayloads.LoginRes;
import ltm.backend.network.protocol.ProtocolPayloads.MatchListSync;
import ltm.backend.network.protocol.ProtocolPayloads.PlayerListSync;
import ltm.backend.network.session.SessionManager;
import ltm.backend.network.session.UserStatus;
import tools.jackson.databind.ObjectMapper;

@SpringBootTest(properties = {"jigsaw.tcp.port=0", "jigsaw.invite.timeout-ms=250"})
class InviteTimeoutTcpIntegrationTest {

    @Autowired
    private TcpServerRunner tcpServerRunner;

    @Autowired
    private SessionManager sessionManager;

    @Autowired
    private ObjectMapper objectMapper;

    private TestClient loginPlayer(String nickname) throws Exception {
        assertTrue(tcpServerRunner.awaitReady(5, TimeUnit.SECONDS));
        TestClient client = new TestClient(tcpServerRunner.getBoundPort(), objectMapper);
        client.sendJson(MessageType.LOGIN_REQ, "{\"nickname\":\"" + nickname + "\",\"role\":\"PLAYER\"}");
        LoginRes res = client.readNextOfType(MessageType.LOGIN_RES, LoginRes.class);
        assertTrue(res.success());
        client.playerId = res.playerId();
        client.readNextOfType(MessageType.PLAYER_LIST_SYNC, PlayerListSync.class);
        client.readNextOfType(MessageType.MATCH_LIST_SYNC, MatchListSync.class);
        return client;
    }

    @Test
    void testInviteExpiresAutomaticallyAndResetsBothToIdle() throws Exception {
        try (TestClient alice = loginPlayer("ttl_alice");
             TestClient bob = loginPlayer("ttl_bob")) {

            alice.sendJson(MessageType.INVITE_REQ, "{\"targetPlayerId\":\"" + bob.playerId + "\"}");
            InviteNotify notify = bob.readNextOfType(MessageType.INVITE_NOTIFY, InviteNotify.class);

            InviteCancelled aliceExpired = alice.readNextOfType(MessageType.INVITE_CANCELLED, InviteCancelled.class);
            InviteCancelled bobExpired = bob.readNextOfType(MessageType.INVITE_CANCELLED, InviteCancelled.class);
            assertEquals("EXPIRED", aliceExpired.reason());
            assertEquals("EXPIRED", bobExpired.reason());

            assertEquals(UserStatus.IDLE, sessionManager.getSessionByUserId(alice.playerId).getStatus());
            assertEquals(UserStatus.IDLE, sessionManager.getSessionByUserId(bob.playerId).getStatus());

            bob.sendJson(MessageType.INVITE_REPLY,
                    "{\"inviteId\":\"" + notify.inviteId() + "\",\"accepted\":true}");
            assertEquals("INVITE_EXPIRED", bob.readNextOfType(MessageType.ERROR_RES, ErrorRes.class).code());
        }
    }
}
