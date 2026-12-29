import 'package:flutter/material.dart';
import 'package:frontend/lobby/lobby_controller.dart';
import 'package:frontend/network/socket_service.dart';
import 'package:frontend/network/tcp_socket_service.dart';
import 'package:frontend/ui/app_strings.dart';
import 'package:frontend/ui/app_theme.dart';
import 'package:frontend/ui/connect_screen.dart';
import 'package:frontend/ui/lobby_shell.dart';
import 'package:frontend/ui/match_prep_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  runApp(const JigsawDuelApp());
}

class JigsawDuelApp extends StatefulWidget {
  final SocketService? socketService;
  final Future<SharedPreferences> Function()? prefsLoader;
  final AppLang initialLang;

  const JigsawDuelApp({
    super.key,
    this.socketService,
    this.prefsLoader,
    this.initialLang = AppLang.vi,
  });

  @override
  State<JigsawDuelApp> createState() => _JigsawDuelAppState();
}

class _JigsawDuelAppState extends State<JigsawDuelApp> {
  late final LobbyController _controller;
  late AppLang _lang;

  @override
  void initState() {
    super.initState();
    _lang = widget.initialLang;
    _controller = LobbyController(
      socketService: widget.socketService ?? TcpSocketService(),
      prefsLoader: widget.prefsLoader,
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _toggleLang() {
    setState(() {
      _lang = _lang == AppLang.vi ? AppLang.en : AppLang.vi;
    });
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Jigsaw Duel',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.build(),
      home: ListenableBuilder(
        listenable: _controller,
        builder: (context, _) {
          if (_controller.activeRoom != null) {
            return MatchPrepScreen(
              controller: _controller,
              lang: _lang,
              onToggleLang: _toggleLang,
            );
          }
          if (_controller.isAuthenticated) {
            return LobbyShell(
              controller: _controller,
              lang: _lang,
              onToggleLang: _toggleLang,
            );
          }
          return ConnectScreen(
            controller: _controller,
            lang: _lang,
            onToggleLang: _toggleLang,
          );
        },
      ),
    );
  }
}
