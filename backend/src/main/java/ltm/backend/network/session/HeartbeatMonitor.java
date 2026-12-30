package ltm.backend.network.session;

import org.springframework.beans.factory.annotation.Value;
import org.springframework.scheduling.annotation.Scheduled;
import org.springframework.stereotype.Component;

import lombok.RequiredArgsConstructor;
import ltm.backend.invite.InviteService;
import ltm.backend.lobby.LobbyService;

@Component
@RequiredArgsConstructor
public class HeartbeatMonitor {

    @Value("${jigsaw.tcp.heartbeat-timeout-ms:15000}")
    private long heartbeatTimeoutMs;

    private final SessionManager sessionManager;
    private final InviteService inviteService;
    private final LobbyService lobbyService;

    @Scheduled(fixedRate = 5000)
    public void checkTimeouts() {
        long now = System.currentTimeMillis();
        for (ClientSession session : sessionManager.getAllSessionsSnapshot()) {
            long idleMs = now - session.getLastHeartBeatTime();
            if (idleMs > heartbeatTimeoutMs) {
                System.out.printf("Heartbeat timeout (%d ms) -> closing session %s (user=%s)%n",
                        idleMs, session.getSessionId(), session.getNickname());

                boolean wasAuthenticated = sessionManager.removeSession(session);
                if (wasAuthenticated) {
                    inviteService.onUserDisconnected(session.getUserId());
                    lobbyService.onUserDisconnected(session);
                }
            }
        }
    }
}
