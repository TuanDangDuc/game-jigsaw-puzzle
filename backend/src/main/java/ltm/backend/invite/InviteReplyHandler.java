package ltm.backend.invite;

import java.io.IOException;

import org.springframework.stereotype.Component;

import lombok.RequiredArgsConstructor;
import ltm.backend.network.handler.PacketHandler;
import ltm.backend.network.protocol.MessageType;
import ltm.backend.network.protocol.Packet;
import ltm.backend.network.protocol.ProtocolPayloads.InviteReply;
import ltm.backend.network.session.ClientSession;
import tools.jackson.databind.ObjectMapper;

@Component
@RequiredArgsConstructor
public class InviteReplyHandler implements PacketHandler {
    private final ObjectMapper objectMapper;
    private final InviteService inviteService;

    @Override
    public byte supportedMessageType() {
        return MessageType.INVITE_REPLY;
    }

    @Override
    public void handle(ClientSession session, Packet packet) throws IOException {
        InviteReply req = packet.payload().length == 0
                ? null
                : objectMapper.readValue(packet.payload(), InviteReply.class);
        inviteService.replyInvite(session, req);
    }
}
