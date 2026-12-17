import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:frontend/lobby/lobby_models.dart';
import 'package:frontend/network/message_type.dart';
import 'package:frontend/network/packet.dart';
import 'package:frontend/network/socket_service.dart';
import 'package:frontend/ui/app_strings.dart';
import 'package:shared_preferences/shared_preferences.dart';

class LobbyController extends ChangeNotifier {
  static const String prefHostKey = 'last_server_ip';
  static const String prefPortKey = 'last_server_port';
  static const String prefNicknameKey = 'last_nickname';
  static const Duration connectTimeout = Duration(seconds: 5);

  static final RegExp _nicknamePattern = RegExp(r'^[a-zA-Z0-9_]{3,20}$');

  final SocketService _socketService;
  final Future<SharedPreferences> Function() _prefsLoader;

  StreamSubscription<Packet>? _packetSub;
  Completer<void>? _pendingLogin;
  String? _pendingHost;
  int? _pendingPort;
  String? _pendingNickname;
  AppLang _activeLang = AppLang.vi;

  SessionUser? _currentUser;
  List<PlayerEntry> _players = const [];
  List<ActiveMatchEntry> _matches = const [];
  bool _isConnecting = false;
  String? _errorMessage;

  LobbyController({
    required SocketService socketService,
    Future<SharedPreferences> Function()? prefsLoader,
  })  : _socketService = socketService,
        _prefsLoader = prefsLoader ?? SharedPreferences.getInstance;

  SessionUser? get currentUser => _currentUser;
  bool get isAuthenticated => _currentUser != null;
  List<PlayerEntry> get players => _players;
  List<ActiveMatchEntry> get matches => _matches;
  bool get isConnecting => _isConnecting;
  String? get errorMessage => _errorMessage;

  Future<({String host, String port, String nickname})> loadSavedSettings() async {
    final prefs = await _prefsLoader();
    return (
      host: prefs.getString(prefHostKey) ?? '',
      port: prefs.getString(prefPortKey) ?? '9090',
      nickname: prefs.getString(prefNicknameKey) ?? '',
    );
  }

  static String? validateHost(String raw, AppStrings s) {
    final host = raw.trim();
    if (host.isEmpty) return s.errInvalidIp;
    if (host.toLowerCase() == 'localhost') return null;
    final parts = host.split('.');
    if (parts.length != 4) return s.errInvalidIp;
    final valid = parts.every((part) {
      if (!RegExp(r'^\d+$').hasMatch(part)) return false;
      final num? val = int.tryParse(part);
      return val != null && val >= 0 && val <= 255;
    });
    return valid ? null : s.errInvalidIp;
  }

  static String? validatePort(String raw, AppStrings s) {
    final port = int.tryParse(raw.trim());
    if (port == null || port < 1024 || port > 65535) {
      return s.errInvalidPort;
    }
    return null;
  }

  static String? validateNickname(String raw, AppStrings s) {
    if (!_nicknamePattern.hasMatch(raw.trim())) {
      return s.errInvalidNick;
    }
    return null;
  }

  void setError(String? message) {
    _errorMessage = message;
    notifyListeners();
  }

  Future<bool> connectAndLogin({
    required String host,
    required int port,
    required String nickname,
    required AppLang lang,
  }) async {
    if (_isConnecting) return false;
    _activeLang = lang;
    final s = AppStrings(lang);

    _isConnecting = true;
    _errorMessage = null;
    _pendingHost = host.trim();
    _pendingPort = port;
    _pendingNickname = nickname.trim();
    notifyListeners();

    final prevSub = _packetSub;
    _packetSub = null;
    if (prevSub != null) {
      unawaited(prevSub.cancel());
    }
    _packetSub = _socketService.onPacket.listen(
      _handlePacket,
      onError: (_) => _handleStreamClosed(s.errDisconnected),
      onDone: () => _handleStreamClosed(s.errDisconnected),
    );

    final loginCompleter = Completer<void>();
    _pendingLogin = loginCompleter;

    try {
      await _socketService.connect(_pendingHost!, port).timeout(connectTimeout);
      _socketService.send(MessageType.loginReq, {
        'nickname': _pendingNickname,
        'role': 'PLAYER',
      });
      await loginCompleter.future.timeout(connectTimeout);
      await _saveSettings(_pendingHost!, port.toString(), _pendingNickname!);
      _isConnecting = false;
      notifyListeners();
      return true;
    } on TimeoutException {
      await _abortLogin(s.errTimeout);
      return false;
    } on SocketException {
      await _abortLogin(s.errRefused);
      return false;
    } catch (err) {
      await _abortLogin(err.toString().replaceFirst('Exception: ', ''));
      return false;
    }
  }

  Future<void> disconnect() async {
    _pendingLogin = null;
    final sub = _packetSub;
    _packetSub = null;
    if (sub != null) {
      unawaited(sub.cancel());
    }
    _currentUser = null;
    _players = const [];
    _matches = const [];
    _isConnecting = false;
    _errorMessage = null;
    notifyListeners();
    await _socketService.disconnect();
  }

  void _handlePacket(Packet packet) {
    final json = packet.json;
    if (json == null) return;

    switch (packet.type) {
      case MessageType.loginRes:
        _handleLoginRes(json);
        break;
      case MessageType.errorRes:
        _handleErrorRes(json);
        break;
      case MessageType.playerListSync:
        final rawPlayers = (json['players'] as List?) ?? const [];
        _players = rawPlayers
            .whereType<Map<String, dynamic>>()
            .map(PlayerEntry.fromJson)
            .toList(growable: false);
        notifyListeners();
        break;
      case MessageType.matchListSync:
        final rawMatches = (json['matches'] as List?) ?? const [];
        _matches = rawMatches
            .whereType<Map<String, dynamic>>()
            .map(ActiveMatchEntry.fromJson)
            .toList(growable: false);
        notifyListeners();
        break;
    }
  }

  void _handleLoginRes(Map<String, dynamic> json) {
    final statusStr = (json['status'] as String?)?.toUpperCase();
    final success = (json['success'] as bool?) ?? (statusStr == 'SUCCESS');

    if (success) {
      final nickname = (json['nickname'] as String?) ?? _pendingNickname ?? '';
      final playerId = (json['playerId'] as String?) ?? (json['userId'] as String?) ?? '';
      final role = (json['role'] as String?) ?? 'PLAYER';
      _currentUser = SessionUser(
        playerId: playerId,
        nickname: nickname,
        role: role,
        host: _pendingHost ?? '',
        port: _pendingPort ?? 9090,
      );
      if (_pendingLogin != null && !_pendingLogin!.isCompleted) {
        _pendingLogin!.complete();
      }
      notifyListeners();
      return;
    }

    final code = (json['code'] as String?) ?? '';
    final message = _mapErrorMessage(code, json['message'] as String?);
    if (_pendingLogin != null && !_pendingLogin!.isCompleted) {
      _pendingLogin!.completeError(Exception(message));
    }
  }

  void _handleErrorRes(Map<String, dynamic> json) {
    final code = (json['code'] as String?) ?? '';
    final message = _mapErrorMessage(code, json['message'] as String?);
    if (_pendingLogin != null && !_pendingLogin!.isCompleted) {
      _pendingLogin!.completeError(Exception(message));
    } else {
      _errorMessage = message;
      notifyListeners();
    }
  }

  String _mapErrorMessage(String code, String? serverMessage) {
    final s = AppStrings(_activeLang);
    switch (code) {
      case 'NICKNAME_TAKEN':
      case 'ERR_USERNAME_TAKEN':
        return s.errNicknameTaken;
      case 'INVALID_NICKNAME':
      case 'ERR_INVALID_USERNAME':
        return s.errInvalidNick;
      default:
        return (serverMessage != null && serverMessage.isNotEmpty)
            ? serverMessage
            : s.errRefused;
    }
  }

  Future<void> _abortLogin(String message) async {
    _pendingLogin = null;
    final sub = _packetSub;
    _packetSub = null;
    if (sub != null) {
      unawaited(sub.cancel());
    }
    _currentUser = null;
    _players = const [];
    _matches = const [];
    _isConnecting = false;
    _errorMessage = message;
    notifyListeners();
    await _socketService.disconnect();
  }

  void _handleStreamClosed(String message) {
    if (_pendingLogin != null && !_pendingLogin!.isCompleted) {
      _pendingLogin!.completeError(Exception(message));
      return;
    }
    if (_currentUser != null) {
      _currentUser = null;
      _players = const [];
      _matches = const [];
      _errorMessage = message;
      notifyListeners();
    }
  }

  Future<void> _saveSettings(String host, String port, String nickname) async {
    final prefs = await _prefsLoader();
    await prefs.setString(prefHostKey, host);
    await prefs.setString(prefPortKey, port);
    await prefs.setString(prefNicknameKey, nickname);
  }

  @override
  void dispose() {
    _packetSub?.cancel();
    super.dispose();
  }
}
