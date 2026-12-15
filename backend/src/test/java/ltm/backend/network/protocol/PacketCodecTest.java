package ltm.backend.network.protocol;

import static org.junit.jupiter.api.Assertions.assertArrayEquals;
import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertThrows;
import static org.junit.jupiter.api.Assertions.assertTrue;
import static org.junit.jupiter.api.Assertions.fail;

import java.io.ByteArrayInputStream;
import java.io.ByteArrayOutputStream;
import java.io.DataInputStream;
import java.io.DataOutputStream;
import java.io.IOException;
import java.io.PipedInputStream;
import java.io.PipedOutputStream;
import java.util.Random;

import org.junit.jupiter.api.Test;

public class PacketCodecTest {

    // Test dính gói tin
    @Test
    void testStickyPacket() throws Exception {
        PipedOutputStream pipedOut = new PipedOutputStream();
        PipedInputStream pipedIn = new PipedInputStream(pipedOut, 64 * 1024);

        int totalPackets = 500;
        Thread writer = Thread.ofVirtual().start(() -> {
            try (DataOutputStream out = new DataOutputStream(pipedOut)) {
                for (int i = 0; i < totalPackets; i++) {
                    String json = "{\"index\":" + i + ",\"msg\":\"hello\"}";
                    PacketCodec.encodeJson(out, (byte) 0x0C, json);
                }
            } catch (IOException e) {
                fail("Writer failed: " + e.getMessage());
            }
        });

        try (DataInputStream in = new DataInputStream(pipedIn)) {
            for (int i = 0; i < totalPackets; i++) {
                Packet packet = PacketCodec.decode(in);
                assertEquals((byte) 0x0C, packet.type());
                assertEquals("{\"index\":" + i + ",\"msg\":\"hello\"}", packet.payloadAsUtf8());
            }
        }
        writer.join();
    }

    // Test phân mảnh gói tin để coi nó ghép lại chuẩn không
    @Test
    void testFragmentation() throws IOException, InterruptedException {
        byte[] originalPayload = new byte[120 * 1024];
        new Random(42).nextBytes(originalPayload);

        ByteArrayOutputStream buffer = new ByteArrayOutputStream();
        PacketCodec.encode(new DataOutputStream(buffer), (byte) 0x0B, originalPayload);
        byte[] fullFrameBytes = buffer.toByteArray();

        PipedOutputStream pipedOut = new PipedOutputStream();
        PipedInputStream pipedIn = new PipedInputStream(pipedOut, 64 * 1024);

        Thread writer = Thread.ofVirtual().start(() -> {
            try (pipedOut) {
                int offset = 0;
                int chunk = 73;

                int count = 0;
                while (offset < fullFrameBytes.length) {
                    int len = Math.min(chunk, fullFrameBytes.length - offset);
                    pipedOut.write(fullFrameBytes, offset, len);
                    pipedOut.flush();
                    offset += len;
                    if (++count % 100 == 0) {
                        Thread.sleep(2);
                    }
                }
            } catch (Exception e) {
                fail("Writer failed: " + e.getMessage());
            }
        });

        try (DataInputStream in = new DataInputStream(pipedIn)) {
            Packet packet = PacketCodec.decode(in);
            assertEquals((byte) 0x0B, packet.type());
            assertArrayEquals(originalPayload, packet.payload());
        }
        writer.join();
    }

    // Test xử lý OOM khi thằng nào đó gửi gói tin giả to đùng
    @Test
    void testOOM() throws IOException {
        ByteArrayOutputStream buffer = new ByteArrayOutputStream();
        new DataOutputStream(buffer).writeInt(PacketCodec.MAX_PACKET_SIZE + 1);

        DataInputStream in = new DataInputStream(new ByteArrayInputStream(buffer.toByteArray()));
        IOException ex = assertThrows(IOException.class, () -> PacketCodec.decode(in));
        assertTrue(ex.getMessage().contains("Invalid packet length"));
    }
}
