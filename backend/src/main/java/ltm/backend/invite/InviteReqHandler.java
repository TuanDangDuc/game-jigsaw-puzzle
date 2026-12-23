package ltm.backend.invite;

import java.io.IOException;

import org.springframework.stereotype.Component;

import lombok.RequiredArgsConstructor;
import ltm.backend.network.handler.PacketHandler;
import ltm.backend.network.protocol.MessageType;
import ltm.backend.network.protocol.Packet;
import ltm.backend.network.protocol.ProtocolPayloads.InviteReq;
import ltm.backend.network.session.ClientSession;
import tools.jackson.databind.ObjectMapper;

@Component
@RequiredArgsConstructor
public class InviteReqHandler implements PacketHandler {
    private final ObjectMapper objectMapper;
    private final InviteService inviteService;

    @Override
    public byte supportedMessageType() {
        return MessageType.INVITE_REQ;
    }

    @Override
    public void handle(ClientSession session, Packet packet) throws IOException {
        InviteReq req = packet.payload().length == 0
                ? null
                : objectMapper.readValue(packet.payload(), InviteReq.class);
        inviteService.sendInvite(session, req);
    }
}
