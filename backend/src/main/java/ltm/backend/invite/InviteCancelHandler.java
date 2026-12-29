package ltm.backend.invite;

import java.io.IOException;

import org.springframework.stereotype.Component;

import lombok.RequiredArgsConstructor;
import ltm.backend.network.handler.PacketHandler;
import ltm.backend.network.protocol.MessageType;
import ltm.backend.network.protocol.Packet;
import ltm.backend.network.protocol.ProtocolPayloads.InviteCancelReq;
import ltm.backend.network.session.ClientSession;
import tools.jackson.databind.ObjectMapper;

@Component
@RequiredArgsConstructor
public class InviteCancelHandler implements PacketHandler {
    private final ObjectMapper objectMapper;
    private final InviteService inviteService;

    @Override
    public byte supportedMessageType() {
        return MessageType.INVITE_CANCEL_REQ;
    }

    @Override
    public void handle(ClientSession session, Packet packet) throws IOException {
        InviteCancelReq req = packet.payload().length == 0
                ? null
                : objectMapper.readValue(packet.payload(), InviteCancelReq.class);
        inviteService.cancelInvite(session, req);
    }
}
