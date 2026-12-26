import 'package:flutter/material.dart';
import 'package:frontend/puzzle/widgets/puzzle_demo_screen.dart';
import 'package:frontend/ui/app_theme.dart';

/// Entry point chạy thử độc lập Puzzle Canvas trên MockSocketService (Tuần 1):
///   flutter run -d windows -t lib/puzzle_demo_main.dart
void main() {
  runApp(const PuzzleDemoApp());
}

class PuzzleDemoApp extends StatelessWidget {
  const PuzzleDemoApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Jigsaw Puzzle Canvas — Demo',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.build(),
      home: const PuzzleDemoScreen(),
    );
  }
}
