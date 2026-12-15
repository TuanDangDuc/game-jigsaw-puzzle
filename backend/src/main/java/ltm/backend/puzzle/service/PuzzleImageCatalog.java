package ltm.backend.puzzle.service;

import java.awt.image.BufferedImage;
import java.io.ByteArrayInputStream;
import java.io.IOException;
import java.security.MessageDigest;
import java.security.NoSuchAlgorithmException;
import java.util.ArrayList;
import java.util.Collection;
import java.util.Collections;
import java.util.HexFormat;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.Optional;
import java.util.concurrent.ThreadLocalRandom;

import javax.imageio.ImageIO;

import org.springframework.beans.factory.annotation.Value;
import org.springframework.core.io.Resource;
import org.springframework.core.io.support.PathMatchingResourcePatternResolver;
import org.springframework.stereotype.Service;

import jakarta.annotation.PostConstruct;
import ltm.backend.puzzle.model.PuzzleImage;

@Service
public class PuzzleImageCatalog {

    @Value("${jigsaw.puzzle.location-pattern:classpath:puzzles/*}")
    private String locationPattern;

    @Value("${jigsaw.puzzle.chunk-size:32768}")
    private int chunkSize;

    @Value("${jigsaw.puzzle.require-square:true}")
    private boolean requireSquare;

    private final Map<String, PuzzleImage> imagesById = new LinkedHashMap<>();
    private List<PuzzleImage> imageList = List.of();

    @PostConstruct
    public void loadImages() throws IOException {
        PathMatchingResourcePatternResolver resolver = new PathMatchingResourcePatternResolver();
        Resource[] resources = resolver.getResources(locationPattern);

        Map<String, PuzzleImage> loaded = new LinkedHashMap<>();
        for (Resource resource : resources) {
            if (!resource.isReadable() || resource.getFilename() == null) {
                continue;
            }
            String fileName = resource.getFilename();
            if (!isSupportedImage(fileName)) {
                continue;
            }

            byte[] bytes = resource.getInputStream().readAllBytes();
            BufferedImage buffered = ImageIO.read(new ByteArrayInputStream(bytes));
            if (buffered == null) {
                throw new IllegalStateException("File không phải ảnh hợp lệ: " + fileName);
            }

            int width = buffered.getWidth();
            int height = buffered.getHeight();
            if (requireSquare && width != height) {
                throw new IllegalStateException(
                        "Ảnh " + fileName + " không có tỷ lệ vuông 1:1 (" + width + "x" + height + ")");
            }

            String imageId = stripExtension(fileName);
            long totalBytes = bytes.length;
            int totalChunks = (int) ((totalBytes + chunkSize - 1) / chunkSize);
            String sha256 = computeSha256Hex(bytes);

            loaded.put(imageId, new PuzzleImage(
                    imageId, fileName, bytes, totalBytes, chunkSize, totalChunks, sha256, width, height
            ));
        }

        this.imagesById.clear();
        this.imagesById.putAll(loaded);
        this.imageList = Collections.unmodifiableList(new ArrayList<>(loaded.values()));
    }

    public Optional<PuzzleImage> findById(String imageId) {
        return Optional.ofNullable(imagesById.get(imageId));
    }

    public PuzzleImage pickRandomImage() {
        if (imageList.isEmpty()) {
            throw new IllegalStateException("Kho ảnh đề mẫu đang rỗng!");
        }
        int idx = ThreadLocalRandom.current().nextInt(imageList.size());
        return imageList.get(idx);
    }

    public Collection<PuzzleImage> getAllImages() {
        return imageList;
    }

    private boolean isSupportedImage(String fileName) {
        String lower = fileName.toLowerCase();
        return lower.endsWith(".jpg") || lower.endsWith(".jpeg") || lower.endsWith(".png");
    }

    private String stripExtension(String fileName) {
        int dot = fileName.lastIndexOf('.');
        return (dot > 0) ? fileName.substring(0, dot) : fileName;
    }

    private String computeSha256Hex(byte[] data) {
        try {
            MessageDigest digest = MessageDigest.getInstance("SHA-256");
            return HexFormat.of().formatHex(digest.digest(data));
        } catch (NoSuchAlgorithmException e) {
            throw new IllegalStateException("SHA-256 algorithm not available", e);
        }
    }
}