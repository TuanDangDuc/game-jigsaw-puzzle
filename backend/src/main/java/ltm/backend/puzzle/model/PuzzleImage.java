package ltm.backend.puzzle.model;

import java.util.Arrays;

public record PuzzleImage(
        String imageId,
        String fileName,
        byte[] rawBytes,
        long totalBytes,
        int chunkSize,
        int totalChunks,
        String sha256Checksum,
        int width,
        int height
) {
    /**
     * Lấy đúng mảng byte của chunk thứ chunkIndex (0 <= chunkIndex < totalChunks).
     * Dùng trực tiếp khi cài đặt gói tin 0x0B IMAGE_CHUNK_DATA.
     */
    public byte[] getChunk(int chunkIndex) {
        if (chunkIndex < 0 || chunkIndex >= totalChunks) {
            throw new IndexOutOfBoundsException("Invalid chunkIndex: " + chunkIndex);
        }
        int start = chunkIndex * chunkSize; // Vị trí bắt đầu của chunk trong rawBytes
        int end = (int) Math.min(start + chunkSize, totalBytes);
        return Arrays.copyOfRange(rawBytes, start, end);
    }
}