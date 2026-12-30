package ltm.backend.network.handler;

import java.io.IOException;

import org.springframework.stereotype.Component;

import lombok.RequiredArgsConstructor;
import ltm.backend.network.protocol.MessageType;
import ltm.backend.network.protocol.Packet;
import ltm.backend.network.protocol.ProtocolPayloads.PingReq;
import ltm.backend.network.protocol.ProtocolPayloads.PongRes;
import ltm.backend.network.session.ClientSession;
import tools.jackson.databind.ObjectMapper;

@Component
@RequiredArgsConstructor
public class PingPacketHandler implements PacketHandler{
    private final ObjectMapper objectMapper;
    private final PacketSender packetSender;


    @Override
    public byte supportedMessageType() {
        return MessageType.PING;
    }

    @Override
    public boolean requiresAuth() {
        return false;
    }

    @Override
    public void handle(ClientSession session, Packet packet) throws IOException {
        session.touchHeartBeat();

        Integer seq = null;
        Long clientTimestamp = null;
        if (packet.payload().length > 0) {
            PingReq req = objectMapper.readValue(packet.payload(), PingReq.class);
            if (req != null) {
                seq = req.seq();
                clientTimestamp = req.timestamp();
            }
        }

        PongRes pong = new PongRes(seq, clientTimestamp, System.currentTimeMillis());
        packetSender.sendJson(session, MessageType.PONG, pong);
    }
}
