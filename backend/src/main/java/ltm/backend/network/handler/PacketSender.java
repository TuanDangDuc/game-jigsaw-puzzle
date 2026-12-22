package ltm.backend.network.handler;

import java.io.IOException;

import org.springframework.stereotype.Component;

import lombok.RequiredArgsConstructor;
import ltm.backend.network.protocol.ErrorCode;
import ltm.backend.network.protocol.MessageType;
import ltm.backend.network.protocol.ProtocolPayloads.ErrorRes;
import ltm.backend.network.session.ClientSession;
import tools.jackson.databind.ObjectMapper;

@Component
@RequiredArgsConstructor
public class PacketSender {
    private final ObjectMapper objectMapper;

    public byte[] toJsonBytes(Object payload) {
        return objectMapper.writeValueAsBytes(payload);
    }

    public void sendJson(ClientSession session, byte messageType, Object payload) throws IOException {
        session.sendPacket(messageType, toJsonBytes(payload));
    }

    public void sendError(ClientSession session, ErrorCode code, String message, Integer refMessageType)
            throws IOException {
        ErrorRes err = new ErrorRes(code.name(), message, refMessageType, System.currentTimeMillis());
        sendJson(session, MessageType.ERROR_RES, err);
    }
}
