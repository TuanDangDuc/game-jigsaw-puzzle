import 'dart:async';
import 'dart:typed_data';
import 'dart:ui' as ui;

class SlicedPuzzleImages {
  final ui.Image sourceImage;
  final Map<int, ui.Image> piecesById;

  const SlicedPuzzleImages({
    required this.sourceImage,
    required this.piecesById,
  });

  /// Giải phóng texture ảnh trên GPU để tránh rò rỉ bộ nhớ.
  void dispose() {
    sourceImage.dispose();
    for (final ui.Image img in piecesById.values) {
      img.dispose();
    }
  }
}

class ImageSlicer {
  ImageSlicer._();

  /// Giải mã mảng byte ảnh (JPG/PNG) thành ui.Image bằng dart:ui.decodeImageFromList.
  static Future<ui.Image> decodeBytes(Uint8List bytes) {
    final Completer<ui.Image> completer = Completer<ui.Image>();
    ui.decodeImageFromList(bytes, (ui.Image decoded) {
      if (!completer.isCompleted) {
        completer.complete(decoded);
      }
    });
    return completer.future;
  }

  /// Cắt ảnh gốc thành rows x cols đối tượng ui.Image độc lập ứng với pieceId (0..rows*cols-1).
  static Future<SlicedPuzzleImages> slice({
    required Uint8List imageBytes,
    required int rows,
    required int cols,
  }) async {
    if (rows <= 0 || cols <= 0) {
      throw ArgumentError('rows and cols must be > 0 (got ${rows}x$cols)');
    }

    final ui.Image source = await decodeBytes(imageBytes);
    final double srcTileW = source.width / cols;
    final double srcTileH = source.height / rows;
    final int outW = srcTileW.round().clamp(1, source.width);
    final int outH = srcTileH.round().clamp(1, source.height);

    final ui.Rect dstRect = ui.Rect.fromLTWH(0, 0, outW.toDouble(), outH.toDouble());
    final ui.Paint paint = ui.Paint()
      ..isAntiAlias = true
      ..filterQuality = ui.FilterQuality.high;

    final Map<int, ui.Image> pieces = <int, ui.Image>{};
    final int totalPieces = rows * cols;

    for (int pieceId = 0; pieceId < totalPieces; pieceId++) {
      final int row = pieceId ~/ cols;
      final int col = pieceId % cols;

      final ui.Rect srcRect = ui.Rect.fromLTRB(
        col * srcTileW,
        row * srcTileH,
        (col + 1) * srcTileW,
        (row + 1) * srcTileH,
      );

      final ui.PictureRecorder recorder = ui.PictureRecorder();
      final ui.Canvas canvas = ui.Canvas(recorder, dstRect);
      canvas.drawImageRect(source, srcRect, dstRect, paint);

      final ui.Picture picture = recorder.endRecording();
      try {
        pieces[pieceId] = await picture.toImage(outW, outH);
      } finally {
        picture.dispose();
      }
    }

    return SlicedPuzzleImages(
      sourceImage: source,
      piecesById: Map<int, ui.Image>.unmodifiable(pieces),
    );
  }
}
