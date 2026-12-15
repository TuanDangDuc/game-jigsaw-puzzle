package ltm.backend.network.protocol;

import java.nio.charset.StandardCharsets;

public record Packet(byte type, byte[] payload) {
    public Packet {
        payload = (payload != null ? payload : new byte[0]);
    }

    public String payloadAsUtf8() {
        return new String(payload, StandardCharsets.UTF_8);
    }
}