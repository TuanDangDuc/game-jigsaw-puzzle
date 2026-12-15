package ltm.backend.network.protocol;

import java.io.DataInputStream;
import java.io.DataOutputStream;
import java.io.IOException;
import java.nio.charset.StandardCharsets;

public final class PacketCodec {

    public static final int MAX_PACKET_SIZE = 5 * 1024 * 1024;
    private PacketCodec(){}

    public static Packet decode(DataInputStream in) throws IOException {
        return decode(in, MAX_PACKET_SIZE);
    }

    public static Packet decode(DataInputStream in, int maxPacketSize) throws IOException {
        int length = in.readInt();
        if (length < 1 || length > maxPacketSize) {
            throw new IOException("Invalid packet length: " + length);
        }

        byte messageType = in.readByte();
        byte[] payload = new byte[length - 1];
        if (payload.length > 0) {
            in.readFully(payload);
        }
        
        return new Packet(messageType, payload);
    }

    public static void encode(DataOutputStream out, byte messageType, byte[] payload) throws IOException {
        byte[] data = (payload != null) ? payload : new byte[0];
        int length = 1 + data.length;
        if (length > MAX_PACKET_SIZE) {
            throw new IllegalArgumentException("Packet too large: " + length);
        }

        out.writeInt(length);
        out.writeByte(messageType);
        if (data.length > 0) {
            out.write(data);
        }
        out.flush();
    }

    public static void encodeJson(DataOutputStream out, byte messageType, String json) throws IOException {
        byte[] data = (json != null) ? json.getBytes(StandardCharsets.UTF_8) : new byte[0];
        
        encode(out, messageType, data);
    }
}
