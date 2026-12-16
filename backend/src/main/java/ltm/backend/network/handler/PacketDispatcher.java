package ltm.backend.network.handler;

import java.io.IOException;
import java.util.HashMap;
import java.util.List;
import java.util.Map;

import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.stereotype.Component;

import ltm.backend.network.protocol.ErrorCode;
import ltm.backend.network.protocol.Packet;
import ltm.backend.network.session.ClientSession;
import tools.jackson.core.JacksonException;

@Component
public class PacketDispatcher {
    private static final Logger log = LoggerFactory.getLogger(PacketDispatcher.class);

    private final Map<Byte, PacketHandler> handlers;
    private final PacketSender packetSender;

    public PacketDispatcher(List<PacketHandler> handlerList, PacketSender packetSender) {
        Map<Byte, PacketHandler> map = new HashMap<>();
        for (PacketHandler handler : handlerList) {
            PacketHandler prev = map.put(handler.supportedMessageType(), handler);
            if (prev != null) {
                throw new IllegalStateException(
                        String.format("Duplicate PacketHandler for type 0x%02X",
                                Byte.toUnsignedInt(handler.supportedMessageType())));
            }
        }
        this.handlers = Map.copyOf(map);
        this.packetSender = packetSender;
    }

    public void dispatch(ClientSession session, Packet packet) throws IOException {
        PacketHandler handler = handlers.get(packet.type());
        int refType = Byte.toUnsignedInt(packet.type());

        if (!session.isAuthenticated() && (handler == null || handler.requiresAuth())) {
            packetSender.sendError(
                    session,
                    ErrorCode.UNAUTHORIZED,
                    "Authentication required before sending this packet",
                    refType);
            return;
        }

        if (handler == null) {
            packetSender.sendError(
                    session,
                    ErrorCode.INVALID_PACKET,
                    String.format("Unsupported message type: 0x%02X", refType),
                    refType);
            return;
        }

        try {
            handler.handle(session, packet);
        } catch (JacksonException e) {
            packetSender.sendError(session, ErrorCode.INVALID_PACKET, "Malformed JSON payload", refType);
        } catch (RuntimeException e) {
            log.error("Unhandled error processing packet type 0x{} for session {}",
                    String.format("%02X", refType), session.getSessionId(), e);
            packetSender.sendError(session, ErrorCode.INTERNAL_ERROR, "Internal server error", refType);
        }
    }
}
