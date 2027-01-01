package ltm.backend.network.protocol;

import java.nio.ByteBuffer;
import java.nio.ByteOrder;
import java.util.Arrays;
import java.util.zip.CRC32;

/**
 * Bộ mã hóa / giải mã payload nhị phân thô cho gói 0x0B IMAGE_CHUNK_DATA theo PROTOCOL.md:
 * [chunkIndex (4 bytes Big-Endian int32)] [crc32 (4 bytes Big-Endian uint32)] [rawData (N bytes)].
 */
public final class ImageChunkCodec {

    public static final int HEADER_SIZE = 8;

    private ImageChunkCodec() {}

    public static byte[] encode(int chunkIndex, byte[] rawData) {
        if (chunkIndex < 0) {
            throw new IllegalArgumentException("chunkIndex must be >= 0: " + chunkIndex);
        }
        if (rawData == null || rawData.length == 0) {
            throw new IllegalArgumentException("rawData must not be null or empty");
        }

        long crc32 = computeCrc32(rawData);
        ByteBuffer buffer = ByteBuffer.allocate(HEADER_SIZE + rawData.length).order(ByteOrder.BIG_ENDIAN);
        buffer.putInt(chunkIndex);
        buffer.putInt((int) crc32);
        buffer.put(rawData);
        return buffer.array();
    }

    public static DecodedImageChunk decode(byte[] payload) {
        if (payload == null || payload.length <= HEADER_SIZE) {
            throw new IllegalArgumentException(
                    "IMAGE_CHUNK_DATA payload must be > " + HEADER_SIZE + " bytes");
        }

        ByteBuffer buffer = ByteBuffer.wrap(payload).order(ByteOrder.BIG_ENDIAN);
        int chunkIndex = buffer.getInt();
        long crc32 = Integer.toUnsignedLong(buffer.getInt());
        byte[] rawData = Arrays.copyOfRange(payload, HEADER_SIZE, payload.length);
        return new DecodedImageChunk(chunkIndex, crc32, rawData);
    }

    public static long computeCrc32(byte[] data) {
        if (data == null) {
            throw new IllegalArgumentException("data must not be null");
        }
        CRC32 crc = new CRC32();
        crc.update(data, 0, data.length);
        return crc.getValue();
    }

    public record DecodedImageChunk(int chunkIndex, long crc32, byte[] rawData) {
        public boolean isCrcValid() {
            return chunkIndex >= 0 && rawData != null && rawData.length > 0 && computeCrc32(rawData) == crc32;
        }
    }
}
