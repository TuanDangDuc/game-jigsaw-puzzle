package ltm.backend.puzzle.handler;

import java.io.IOException;

import org.springframework.stereotype.Component;

import lombok.RequiredArgsConstructor;
import ltm.backend.network.handler.PacketHandler;
import ltm.backend.network.protocol.MessageType;
import ltm.backend.network.protocol.Packet;
import ltm.backend.network.protocol.ProtocolPayloads.ClientReadyReq;
import ltm.backend.network.session.ClientSession;
import ltm.backend.puzzle.service.MatchImageTransferService;
import tools.jackson.databind.ObjectMapper;

@Component
@RequiredArgsConstructor
public class ClientReadyHandler implements PacketHandler {
    private final ObjectMapper objectMapper;
    private final MatchImageTransferService matchImageTransferService;

    @Override
    public byte supportedMessageType() {
        return MessageType.CLIENT_READY;
    }

    @Override
    public void handle(ClientSession session, Packet packet) throws IOException {
        ClientReadyReq req = packet.payload().length == 0
                ? null
                : objectMapper.readValue(packet.payload(), ClientReadyReq.class);
        matchImageTransferService.handleClientReady(session, req);
    }
}
