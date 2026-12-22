package ltm.backend.network.handler;

import java.io.IOException;
import java.util.regex.Pattern;

import org.springframework.stereotype.Component;

import lombok.RequiredArgsConstructor;
import ltm.backend.lobby.LobbyService;
import ltm.backend.network.protocol.ErrorCode;
import ltm.backend.network.protocol.MessageType;
import ltm.backend.network.protocol.Packet;
import ltm.backend.network.protocol.ProtocolPayloads.LoginReq;
import ltm.backend.network.protocol.ProtocolPayloads.LoginRes;
import ltm.backend.network.session.ClientSession;
import ltm.backend.network.session.SessionManager;
import ltm.backend.network.session.UserRole;
import tools.jackson.databind.ObjectMapper;

@Component
@RequiredArgsConstructor
public class LoginPacketHandler implements PacketHandler {
    private static final Pattern NICKNAME_PATTERN = Pattern.compile("^[a-zA-Z0-9_]{3,20}$");
    private static final int REF_LOGIN_REQ = Byte.toUnsignedInt(MessageType.LOGIN_REQ);

    private final ObjectMapper objectMapper;
    private final SessionManager sessionManager;
    private final PacketSender packetSender;
    private final LobbyService lobbyService;

    @Override
    public byte supportedMessageType() {
        return MessageType.LOGIN_REQ;
    }

    @Override
    public boolean requiresAuth() {
        return false;
    }

    @Override
    public void handle(ClientSession session, Packet packet) throws IOException {
        if (session.isAuthenticated()) {
            packetSender.sendError(session, ErrorCode.INVALID_PACKET, "Session is already authenticated", REF_LOGIN_REQ);
            return;
        }
        if (packet.payload().length == 0) {
            packetSender.sendError(session, ErrorCode.INVALID_PACKET, "Empty login payload", REF_LOGIN_REQ);
            return;
        }

        LoginReq req = objectMapper.readValue(packet.payload(), LoginReq.class);
        if (req == null) {
            packetSender.sendError(session, ErrorCode.INVALID_PACKET, "Invalid login payload", REF_LOGIN_REQ);
            return;
        }

        if (req.nickname() == null || !NICKNAME_PATTERN.matcher(req.nickname()).matches()) {
            sendLoginFailure(
                    session,
                    ErrorCode.INVALID_NICKNAME,
                    "Nickname must be 3-20 characters (letters, digits, underscore only)");
            return;
        }

        UserRole role;
        try {
            role = UserRole.parseOrDefault(req.role());
        } catch (IllegalArgumentException e) {
            sendLoginFailure(session, ErrorCode.INVALID_PACKET, "Invalid role. Expected PLAYER or SPECTATOR");
            return;
        }

        if (!sessionManager.authenticateSession(session, req.nickname(), role)) {
            sendLoginFailure(session, ErrorCode.NICKNAME_TAKEN, "Nickname is already in use");
            return;
        }

        packetSender.sendJson(
                session,
                MessageType.LOGIN_RES,
                LoginRes.ok(session.getUserId(), session.getNickname(), role.name(), System.currentTimeMillis()));
        lobbyService.onUserLoggedIn(session);
    }

    private void sendLoginFailure(ClientSession session, ErrorCode errorCode, String message) throws IOException {
        packetSender.sendJson(session, MessageType.LOGIN_RES, LoginRes.fail(System.currentTimeMillis(), message));
        packetSender.sendError(session, errorCode, message, REF_LOGIN_REQ);
    }
}
