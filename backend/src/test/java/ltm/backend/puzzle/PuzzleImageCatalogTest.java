package ltm.backend.puzzle;

import static org.junit.jupiter.api.Assertions.*;

import java.awt.image.BufferedImage;
import java.io.ByteArrayOutputStream;
import java.io.IOException;
import java.nio.file.Files;
import java.nio.file.Path;
import java.security.MessageDigest;
import java.security.NoSuchAlgorithmException;
import java.util.HexFormat;

import javax.imageio.ImageIO;

import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.io.TempDir;

import ltm.backend.puzzle.model.PuzzleImage;
import ltm.backend.puzzle.service.PuzzleImageCatalog;

class PuzzleImageCatalogTest {

    @Test
    void loadImages_loadsAllSquareSampleAssetsWithValidChunksAndSha256() throws IOException, NoSuchAlgorithmException {
        PuzzleImageCatalog catalog = new PuzzleImageCatalog("classpath:puzzles/*", 32768, true);
        catalog.loadImages();

        assertEquals(5, catalog.getAllImages().size(), "Kho ảnh mẫu phải có đủ 5 ảnh trong resources/puzzles/");

        for (PuzzleImage image : catalog.getAllImages()) {
            assertNotNull(image.imageId());
            assertFalse(image.imageId().isBlank());
            assertEquals(image.width(), image.height(), "Ảnh phải vuông 1:1: " + image.fileName());
            assertTrue(image.totalBytes() > 0);
            assertEquals(32768, image.chunkSize());

            int expectedChunks = (int) Math.ceil((double) image.totalBytes() / image.chunkSize());
            assertEquals(expectedChunks, image.totalChunks());
            assertEquals(64, image.sha256Checksum().length());

            // Ghép lại toàn bộ các chunk và kiểm tra khớp nguyên vẹn SHA-256 ảnh gốc
            ByteArrayOutputStream reassembled = new ByteArrayOutputStream();
            for (int i = 0; i < image.totalChunks(); i++) {
                byte[] chunk = image.getChunk(i);
                assertTrue(chunk.length > 0 && chunk.length <= image.chunkSize());
                reassembled.write(chunk);
            }
            byte[] merged = reassembled.toByteArray();
            assertArrayEquals(image.rawBytes(), merged);

            String recomputedSha256 = HexFormat.of()
                    .formatHex(MessageDigest.getInstance("SHA-256").digest(merged));
            assertEquals(image.sha256Checksum(), recomputedSha256);

            // Kiểm tra truy cập ngoài biên chunkIndex
            assertThrows(IndexOutOfBoundsException.class, () -> image.getChunk(-1));
            assertThrows(IndexOutOfBoundsException.class, () -> image.getChunk(image.totalChunks()));
        }

        // Kiểm tra tra cứu findById & pickRandomImage
        assertTrue(catalog.findById("img_landscape_01").isPresent());
        assertTrue(catalog.findById("non_existent_id").isEmpty());
        assertTrue(catalog.findById(null).isEmpty());
        assertNotNull(catalog.pickRandomImage());
    }

    @Test
    void loadImages_rejectsNonSquareImageWhenRequireSquareEnabled(@TempDir Path tempDir) throws IOException {
        BufferedImage rect = new BufferedImage(800, 600, BufferedImage.TYPE_INT_RGB);
        Path imgFile = tempDir.resolve("not_square.png");
        ImageIO.write(rect, "png", imgFile.toFile());

        String pattern = tempDir.toUri().toString() + "*";
        PuzzleImageCatalog catalog = new PuzzleImageCatalog(pattern, 32768, true);

        IllegalStateException ex = assertThrows(IllegalStateException.class, catalog::loadImages);
        assertTrue(ex.getMessage().contains("1:1"));
    }

    @Test
    void loadImages_rejectsCorruptedOrEmptyImage(@TempDir Path tempDir) throws IOException {
        Path badFile = tempDir.resolve("broken.jpg");
        Files.writeString(badFile, "not a real jpeg");

        String pattern = tempDir.toUri().toString() + "*";
        PuzzleImageCatalog catalog = new PuzzleImageCatalog(pattern, 32768, true);

        assertThrows(IllegalStateException.class, catalog::loadImages);
    }

    @Test
    void constructor_rejectsNonPositiveChunkSize() {
        assertThrows(IllegalArgumentException.class, () -> new PuzzleImageCatalog("classpath:puzzles/*", 0, true));
        assertThrows(IllegalArgumentException.class, () -> new PuzzleImageCatalog("classpath:puzzles/*", -1024, true));
    }
}
