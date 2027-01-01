package ltm.backend.puzzle.handler;

import java.io.IOException;

import org.springframework.stereotype.Component;

import lombok.RequiredArgsConstructor;
import ltm.backend.network.handler.PacketHandler;
import ltm.backend.network.protocol.MessageType;
import ltm.backend.network.protocol.Packet;
import ltm.backend.network.protocol.ProtocolPayloads.ImageChunkReq;
import ltm.backend.network.session.ClientSession;
import ltm.backend.puzzle.service.MatchImageTransferService;
import tools.jackson.databind.ObjectMapper;

@Component
@RequiredArgsConstructor
public class ImageChunkReqHandler implements PacketHandler {
    private final ObjectMapper objectMapper;
    private final MatchImageTransferService matchImageTransferService;

    @Override
    public byte supportedMessageType() {
        return MessageType.IMAGE_CHUNK_REQ;
    }

    @Override
    public void handle(ClientSession session, Packet packet) throws IOException {
        ImageChunkReq req = packet.payload().length == 0
                ? null
                : objectMapper.readValue(packet.payload(), ImageChunkReq.class);
        matchImageTransferService.handleChunkRequest(session, req);
    }
}
