package ltm.backend.lobby;

import java.io.IOException;
import java.util.List;

import org.springframework.beans.factory.ObjectProvider;
import org.springframework.stereotype.Service;

import lombok.RequiredArgsConstructor;
import ltm.backend.network.handler.PacketSender;
import ltm.backend.network.protocol.MessageType;
import ltm.backend.network.protocol.ProtocolPayloads.MatchListSync;
import ltm.backend.network.protocol.ProtocolPayloads.MatchSummary;
import ltm.backend.network.protocol.ProtocolPayloads.PlayerInfo;
import ltm.backend.network.protocol.ProtocolPayloads.PlayerListSync;
import ltm.backend.network.session.ClientSession;
import ltm.backend.network.session.SessionManager;
import ltm.backend.network.session.UserRole;
import ltm.backend.network.session.UserStatus;

@Service
@RequiredArgsConstructor
public class LobbyService {
    private final SessionManager sessionManager;
    private final PacketSender packetSender;
    private final ObjectProvider<ActiveMatchProvider> activeMatchProvider;

    public void broadcastPlayerList() {
        byte[] payload = packetSender.toJsonBytes(buildPlayerListSync());
        sessionManager.broadcastToLobby(MessageType.PLAYER_LIST_SYNC, payload);
    }

    public void broadcastMatchList() {
        byte[] payload = packetSender.toJsonBytes(buildMatchListSync());
        sessionManager.broadcastToLobby(MessageType.MATCH_LIST_SYNC, payload);
    }

    public void broadcastLobbyState() {
        broadcastPlayerList();
        broadcastMatchList();
    }

    public void sendPlayerListTo(ClientSession session) {
        if (session == null || !session.isActive()) {
            return;
        }
        try {
            packetSender.sendJson(session, MessageType.PLAYER_LIST_SYNC, buildPlayerListSync());
        } catch (IOException e) {
            session.close();
        }
    }

    public void sendMatchListTo(ClientSession session) {
        if (session == null || !session.isActive()) {
            return;
        }
        try {
            packetSender.sendJson(session, MessageType.MATCH_LIST_SYNC, buildMatchListSync());
        } catch (IOException e) {
            session.close();
        }
    }

    public void onUserLoggedIn(ClientSession session) {
        if (session == null) {
            return;
        }
        if (session.getRole() == UserRole.PLAYER) {
            broadcastPlayerList();
        } else {
            sendPlayerListTo(session);
        }
        sendMatchListTo(session);
    }

    public void onUserDisconnected(ClientSession session) {
        if (session != null && session.getRole() == UserRole.PLAYER) {
            broadcastPlayerList();
        }
    }

    public boolean updateUserStatusAndBroadcast(String playerId, UserStatus newStatus) {
        if (!sessionManager.updateUserStatus(playerId, newStatus)) {
            return false;
        }
        broadcastPlayerList();
        return true;
    }

    private PlayerListSync buildPlayerListSync() {
        List<PlayerInfo> players = sessionManager.getOnlinePlayersSnapshot().stream()
                .map(s -> new PlayerInfo(s.getUserId(), s.getNickname(), s.getStatus().name()))
                .toList();
        return new PlayerListSync(players, System.currentTimeMillis());
    }

    private MatchListSync buildMatchListSync() {
        ActiveMatchProvider provider = activeMatchProvider.getIfAvailable();
        List<MatchSummary> matches = provider != null ? provider.getActiveMatches() : List.of();
        return new MatchListSync(matches, System.currentTimeMillis());
    }
}
