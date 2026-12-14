package ltm.backend.network.session;

import java.io.IOException;
import java.util.concurrent.ConcurrentHashMap;

import org.springframework.stereotype.Component;

@Component
public class SessionManager {
    private final ConcurrentHashMap<String, ClientSession> sessionsById = new ConcurrentHashMap<>();
    private final ConcurrentHashMap<String, ClientSession> sessionsByUserId = new ConcurrentHashMap<>();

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

    public ClientSession getSessionById(String sessionId) {
        return sessionId != null ? sessionsById.get(sessionId) : null;
    }

    public ClientSession getSessionByUserId(String userId) {
        return userId != null ? sessionsByUserId.get(userId) : null;
    }

    public int getActiveSessionCount() {
        return sessionsById.size();
    }

    public void removeSession(ClientSession session) {
        if (session == null) return;
        sessionsById.remove(session.getSessionId(), session);

        String userId = session.getUserId();
        if (userId != null) {
            sessionsByUserId.remove(userId, session);
        }
        session.close();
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
    }
}
