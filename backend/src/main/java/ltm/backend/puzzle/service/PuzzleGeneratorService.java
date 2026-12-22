package ltm.backend.puzzle.service;

import java.util.ArrayList;
import java.util.Collections;
import java.util.List;
import java.util.Objects;
import java.util.Random;
import java.util.concurrent.ThreadLocalRandom;

import org.springframework.stereotype.Service;

import lombok.RequiredArgsConstructor;
import ltm.backend.puzzle.model.DifficultyLevel;
import ltm.backend.puzzle.model.PuzzleDefinition;
import ltm.backend.puzzle.model.PuzzleImage;
import ltm.backend.puzzle.model.PuzzlePiece;

@Service
@RequiredArgsConstructor
public class PuzzleGeneratorService {

    private final PuzzleImageCatalog imageCatalog;

    /**
     * Tạo bộ đề với ảnh ngẫu nhiên trong kho và seed ngẫu nhiên cho 1 phòng mới.
     */
    public PuzzleDefinition generate(DifficultyLevel difficulty) {
        long seed = ThreadLocalRandom.current().nextLong();
        return generate(difficulty, seed);
    }

    /**
     * Tạo bộ đề với ảnh ngẫu nhiên trong kho và seed cố định.
     */
    public PuzzleDefinition generate(DifficultyLevel difficulty, long seed) {
        Objects.requireNonNull(imageCatalog, "imageCatalog must not be null");
        PuzzleImage image = imageCatalog.pickRandomImage();
        return generate(image, difficulty, seed);
    }

    /**
     * Tạo bộ đề theo imageId cụ thể trong kho và seed cố định.
     */
    public PuzzleDefinition generate(String imageId, DifficultyLevel difficulty, long seed) {
        Objects.requireNonNull(imageCatalog, "imageCatalog must not be null");
        Objects.requireNonNull(imageId, "imageId must not be null");
        PuzzleImage image = imageCatalog.findById(imageId)
                .orElseThrow(() -> new IllegalArgumentException("Không tìm thấy ảnh với imageId: " + imageId));
        return generate(image, difficulty, seed);
    }

    /**
     * Tạo bộ đề với ảnh cụ thể và seed cố định (deterministic - cùng seed luôn sinh ra cùng thứ tự xáo trộn).
     */
    public PuzzleDefinition generate(PuzzleImage image, DifficultyLevel difficulty, long seed) {
        Objects.requireNonNull(image, "image must not be null");
        Objects.requireNonNull(difficulty, "difficulty must not be null");

        int cols = difficulty.getCols();
        int totalPieces = difficulty.getTotalPieces();

        // 1. Sinh đầy đủ M x N mảnh ghép kèm vị trí đích đúng (targetRow, targetCol)
        List<PuzzlePiece> pieces = new ArrayList<>(totalPieces);
        List<Integer> originalOrder = new ArrayList<>(totalPieces);
        for (int pieceId = 0; pieceId < totalPieces; pieceId++) {
            int targetRow = pieceId / cols;
            int targetCol = pieceId % cols;
            pieces.add(new PuzzlePiece(pieceId, targetRow, targetCol));
            originalOrder.add(pieceId);
        }

        // 2. Xáo trộn mảng thứ tự mảnh bằng Fisher-Yates (Collections.shuffle) với seed cố định
        List<Integer> shuffled = new ArrayList<>(originalOrder);
        Random random = new Random(seed);
        if (totalPieces > 1) {
            do {
                Collections.shuffle(shuffled, random);
            } while (shuffled.equals(originalOrder));
        }

        return new PuzzleDefinition(
                image,
                difficulty,
                seed,
                List.copyOf(pieces),
                List.copyOf(shuffled)
        );
    }
}
