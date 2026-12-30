package ltm.backend.network.session;

import java.io.IOException;
import java.util.Comparator;
import java.util.List;
import java.util.Locale;
import java.util.UUID;
import java.util.concurrent.ConcurrentHashMap;

import org.springframework.stereotype.Component;

@Component
public class SessionManager {
    private final ConcurrentHashMap<String, ClientSession> sessionsById = new ConcurrentHashMap<>();
    private final ConcurrentHashMap<String, ClientSession> sessionsByUserId = new ConcurrentHashMap<>();
    private final ConcurrentHashMap<String, ClientSession> sessionsByNickname = new ConcurrentHashMap<>();

    public void registerSession(ClientSession session) {
        if (session == null) return;
        sessionsById.put(session.getSessionId(), session);
    }

    public boolean bindUserToSession(String sessionId, String userId) {
        if (sessionId == null || userId == null || userId.isBlank()) {
            return false;
        }
        ClientSession newSession = sessionsById.get(sessionId);
        if (newSession == null || !newSession.isActive()) {
            return false;
        }

        ClientSession oldSession = sessionsByUserId.put(userId, newSession);
        newSession.setUserId(userId);

        if (oldSession != null && !oldSession.getSessionId().equals(sessionId)) {
            oldSession.setUserId(null);
            sessionsById.remove(oldSession.getSessionId(), oldSession);
            oldSession.close();
        }
        return true;
    }

    public boolean authenticateSession(ClientSession session, String nickname, UserRole role) {
        if (session == null || nickname == null || role == null) {
            return false;
        }
        synchronized (session) {
            if (!session.isActive()
                    || session.isAuthenticated()
                    || !sessionsById.containsKey(session.getSessionId())) {
                return false;
            }

            String key = nickname.toLowerCase(Locale.ROOT);
            if (sessionsByNickname.putIfAbsent(key, session) != null) {
                return false;
            }

            String playerId;
            do {
                playerId = "usr_" + UUID.randomUUID().toString().replace("-", "").substring(0, 8);
            } while (sessionsByUserId.putIfAbsent(playerId, session) != null);

            session.setUserId(playerId);
            session.setNickname(nickname);
            session.setRole(role);
            session.setStatus(UserStatus.IDLE);

            if (!session.isActive()) {
                sessionsByNickname.remove(key, session);
                sessionsByUserId.remove(playerId, session);
                return false;
            }
            return true;
        }
    }

    public boolean updateUserStatus(String playerId, UserStatus newStatus) {
        if (playerId == null || newStatus == null) {
            return false;
        }
        ClientSession session = sessionsByUserId.get(playerId);
        if (session == null) {
            return false;
        }
        synchronized (session) {
            if (!session.isActive() || !session.isAuthenticated() || session.getStatus() == newStatus) {
                return false;
            }
            session.setStatus(newStatus);
            return true;
        }
    }

    public ClientSession getSessionById(String sessionId) {
        return sessionId != null ? sessionsById.get(sessionId) : null;
    }

    public ClientSession getSessionByUserId(String userId) {
        return userId != null ? sessionsByUserId.get(userId) : null;
    }

    public ClientSession getSessionByNickname(String nickname) {
        return nickname != null ? sessionsByNickname.get(nickname.toLowerCase(Locale.ROOT)) : null;
    }

    public List<ClientSession> getOnlinePlayersSnapshot() {
        return sessionsById.values().stream()
                .filter(s -> s.isActive() && s.isAuthenticated() && s.getRole() == UserRole.PLAYER)
                .sorted(Comparator.comparing(ClientSession::getNickname, String.CASE_INSENSITIVE_ORDER))
                .toList();
    }

    public int getActiveSessionCount() {
        return sessionsById.size();
    }

    public boolean removeSession(ClientSession session) {
        if (session == null) {
            return false;
        }
        boolean removed = sessionsById.remove(session.getSessionId(), session);

        String userId = session.getUserId();
        if (userId != null) {
            sessionsByUserId.remove(userId, session);
        }

        String nickname = session.getNickname();
        if (nickname != null) {
            sessionsByNickname.remove(nickname.toLowerCase(Locale.ROOT), session);
        }

        session.close();
        return removed && session.isAuthenticated();
    }

    public void broadcastToLobby(byte messageType, byte[] payload) {
        for (ClientSession session : sessionsById.values()) {
            if (session.isActive() && session.isInLobby()) {
                try {
                    session.sendPacket(messageType, payload);
                } catch (IOException e) {
                    session.close();
                }
            }
        }
    }

    public void broadcastToRoom(String roomId, byte messageType, byte[] payload) {
        if (roomId == null) return;
        for (ClientSession session : sessionsById.values()) {
            if (roomId.equals(session.getCurrentRoomId()) && session.isActive()) {
                try {
                    session.sendPacket(messageType, payload);
                } catch (IOException e) {
                    removeSession(session);
                }
            }
        }
    }

    public void closeAllSessions() {
        for (ClientSession session : sessionsById.values()) {
            session.close();
        }
        sessionsById.clear();
        sessionsByUserId.clear();
        sessionsByNickname.clear();
    }

    public List<ClientSession> getAllSessionsSnapshot() {
        return List.copyOf(sessionsById.values());
    }
}
