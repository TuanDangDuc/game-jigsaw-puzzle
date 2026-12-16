package ltm.backend.network.handler;

import java.io.IOException;

import ltm.backend.network.protocol.Packet;
import ltm.backend.network.session.ClientSession;

public interface PacketHandler {
    byte supportedMessageType();

    default boolean requiresAuth() {
        return true;
    }

    void handle(ClientSession session, Packet packet) throws IOException;
}
