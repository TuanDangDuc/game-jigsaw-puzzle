import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:frontend/network/mock_socket_service.dart';
import 'package:frontend/puzzle/models/puzzle_init_data.dart';
import 'package:frontend/puzzle/widgets/puzzle_canvas_widget.dart';
import 'package:frontend/ui/app_theme.dart';

class PuzzleDemoScreen extends StatefulWidget {
  final String assetPath;

  const PuzzleDemoScreen({
    super.key,
    this.assetPath = 'assets/puzzles/img_landscape_01.jpg',
  });

  @override
  State<PuzzleDemoScreen> createState() => _PuzzleDemoScreenState();
}

class _PuzzleDemoScreenState extends State<PuzzleDemoScreen> {
  final MockSocketService _mockSocket = MockSocketService();
  int _gridSize = 4;
  int _seed = 2026;
  PuzzleInitData? _initData;

  @override
  void initState() {
    super.initState();
    _loadMockBoard(_gridSize, _seed);
  }

  Future<void> _loadMockBoard(int size, int seed) async {
    await _mockSocket.connect('127.0.0.1', 9090);
    _mockSocket.configureMockBoard(rows: size, cols: size);

    final ByteData data = await rootBundle.load(widget.assetPath);
    final Uint8List bytes = data.buffer.asUint8List();

    final List<int> shuffled = List<int>.generate(size * size, (int i) => i);
    final Random rng = Random(seed);
    do {
      shuffled.shuffle(rng);
    } while (_isIdentityOrder(shuffled));

    if (!mounted) return;
    setState(() {
      _gridSize = size;
      _seed = seed;
      _initData = PuzzleInitData(
        roomId: 'room_mock_01',
        matchId: 'match_mock_01',
        imageId: 'img_landscape_01',
        gridRows: size,
        gridCols: size,
        shuffledPieceIds: shuffled,
        imageBytes: bytes,
      );
    });
  }

  bool _isIdentityOrder(List<int> list) {
    for (int i = 0; i < list.length; i++) {
      if (list[i] != i) return false;
    }
    return true;
  }

  @override
  void dispose() {
    _mockSocket.disconnect();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: PastelBackdrop(
        child: SafeArea(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 16, 24, 8),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const PuzzleLogoIcon(size: 32),
                        const SizedBox(width: 10),
                        Text(
                          'Puzzle Canvas (MockSocketService)',
                          style: AppTheme.display(size: 22),
                        ),
                      ],
                    ),
                    Wrap(
                      spacing: 8,
                      children: [
                        for (final int size in const <int>[4, 5])
                          StickerButton(
                            key: Key('btn_grid_${size}x$size'),
                            compact: true,
                            background: _gridSize == size ? AppColors.yellow : AppColors.card,
                            onPressed: () => _loadMockBoard(size, _seed),
                            child: Text('${size}x$size'),
                          ),
                        StickerButton(
                          key: const Key('btn_reshuffle'),
                          compact: true,
                          background: AppColors.sky,
                          onPressed: () => _loadMockBoard(_gridSize, _seed + 1),
                          child: const Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.shuffle_rounded, size: 15),
                              SizedBox(width: 5),
                              Text('Trộn lại'),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              Expanded(
                child: _initData == null
                    ? const Center(child: CircularProgressIndicator())
                    : PuzzleCanvasWidget(
                        key: ValueKey<String>('board_${_gridSize}_$_seed'),
                        initData: _initData!,
                        socketService: _mockSocket,
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
