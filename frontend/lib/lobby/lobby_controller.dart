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

  int _serverClockOffsetMs = 0;
  OutgoingInvite? _outgoingInvite;
  IncomingInvite? _incomingInvite;
  JoinedRoomInfo? _activeRoom;
  bool _isSubmittingInviteAction = false;
  String? _lobbyNotice;
  int _lobbyNoticeVersion = 0;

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

  OutgoingInvite? get outgoingInvite => _outgoingInvite;
  IncomingInvite? get incomingInvite => _incomingInvite;
  JoinedRoomInfo? get activeRoom => _activeRoom;
  bool get isSubmittingInviteAction => _isSubmittingInviteAction;
  bool get hasPendingInviteOrRoom =>
      _outgoingInvite != null || _incomingInvite != null || _activeRoom != null;
  String? get lobbyNotice => _lobbyNotice;
  int get lobbyNoticeVersion => _lobbyNoticeVersion;

  int remainingMsFor(int expiresAtUtcMs) {
    final nowServerUtc = DateTime.now().toUtc().millisecondsSinceEpoch + _serverClockOffsetMs;
    return (expiresAtUtcMs - nowServerUtc).clamp(0, 30000);
  }

  void clearLobbyNotice() {
    _lobbyNotice = null;
  }

  void _postNotice(String message) {
    _lobbyNotice = message;
    _lobbyNoticeVersion++;
  }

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

  void sendInvite(PlayerEntry target, AppLang lang) {
    if (!isAuthenticated || hasPendingInviteOrRoom) return;
    if (target.status != PlayerStatus.idle || target.playerId == _currentUser?.playerId) {
      return;
    }
    _activeLang = lang;
    final s = AppStrings(lang);
    final nowServerUtc = DateTime.now().toUtc().millisecondsSinceEpoch + _serverClockOffsetMs;
    _outgoingInvite = OutgoingInvite(
      targetPlayerId: target.playerId,
      targetNickname: target.nickname,
      expiresAtUtcMs: nowServerUtc + 30000,
    );
    _isSubmittingInviteAction = false;
    notifyListeners();

    try {
      _socketService.send(MessageType.inviteReq, {'targetPlayerId': target.playerId});
    } catch (_) {
      _outgoingInvite = null;
      _postNotice(s.errSendFailed);
      notifyListeners();
    }
  }

  void cancelOutgoingInvite(AppLang lang) {
    final outgoing = _outgoingInvite;
    if (outgoing == null || _isSubmittingInviteAction) return;
    _activeLang = lang;
    final s = AppStrings(lang);
    _isSubmittingInviteAction = true;
    notifyListeners();

    try {
      _socketService.send(
        MessageType.inviteCancelReq,
        {'targetPlayerId': outgoing.targetPlayerId},
      );
    } catch (_) {
      _outgoingInvite = null;
      _isSubmittingInviteAction = false;
      _postNotice(s.errSendFailed);
      notifyListeners();
    }
  }

  void replyToIncomingInvite(bool accepted, AppLang lang) {
    final incoming = _incomingInvite;
    if (incoming == null || _isSubmittingInviteAction) return;
    _activeLang = lang;
    final s = AppStrings(lang);
    _isSubmittingInviteAction = true;

    try {
      _socketService.send(MessageType.inviteReply, {
        'inviteId': incoming.inviteId,
        'accepted': accepted,
      });
      if (!accepted) {
        // BE #12 sends 0x17 DECLINED only to the challenger, so close locally right away.
        _incomingInvite = null;
        _isSubmittingInviteAction = false;
        _postNotice(s.noticeInviteDeclined);
      }
      notifyListeners();
    } catch (_) {
      _incomingInvite = null;
      _isSubmittingInviteAction = false;
      _postNotice(s.errSendFailed);
      notifyListeners();
    }
  }

  void handleLocalInviteExpired(AppLang lang) {
    if (_outgoingInvite == null && _incomingInvite == null) return;
    _activeLang = lang;
    _outgoingInvite = null;
    _incomingInvite = null;
    _isSubmittingInviteAction = false;
    _postNotice(AppStrings(lang).noticeInviteExpired);
    notifyListeners();
  }

  Future<void> disconnect() async {
    _pendingLogin = null;
    final sub = _packetSub;
    _packetSub = null;
    if (sub != null) {
      unawaited(sub.cancel());
    }
    _clearSessionState();
    _errorMessage = null;
    notifyListeners();
    await _socketService.disconnect();
  }

  void _clearSessionState() {
    _currentUser = null;
    _players = const [];
    _matches = const [];
    _isConnecting = false;
    _serverClockOffsetMs = 0;
    _outgoingInvite = null;
    _incomingInvite = null;
    _activeRoom = null;
    _isSubmittingInviteAction = false;
    _lobbyNotice = null;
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
      case MessageType.inviteNotify:
        if (!isAuthenticated || _activeRoom != null) return;
        _outgoingInvite = null;
        _incomingInvite = IncomingInvite.fromJson(json);
        _isSubmittingInviteAction = false;
        notifyListeners();
        break;
      case MessageType.inviteCancelled:
        _handleInviteCancelled(json);
        break;
      case MessageType.roomJoined:
        _outgoingInvite = null;
        _incomingInvite = null;
        _isSubmittingInviteAction = false;
        _activeRoom = JoinedRoomInfo.fromJson(json);
        notifyListeners();
        break;
    }
  }

  void _handleInviteCancelled(Map<String, dynamic> json) {
    final reason = ((json['reason'] as String?) ?? '').toUpperCase();
    final fromPlayerId = (json['fromPlayerId'] as String?) ?? '';
    final s = AppStrings(_activeLang);

    _outgoingInvite = null;
    _incomingInvite = null;
    _isSubmittingInviteAction = false;

    switch (reason) {
      case 'CANCELLED':
        _postNotice(fromPlayerId == _currentUser?.playerId
            ? s.noticeInviteCancelled
            : s.noticeOpponentCancelled);
        break;
      case 'DECLINED':
        _postNotice(s.noticeInviteDeclined);
        break;
      case 'EXPIRED':
        _postNotice(s.noticeInviteExpired);
        break;
      case 'DISCONNECTED':
        _postNotice(s.noticeOpponentDisconnected);
        break;
    }
    notifyListeners();
  }

  void _handleLoginRes(Map<String, dynamic> json) {
    final statusStr = (json['status'] as String?)?.toUpperCase();
    final success = (json['success'] as bool?) ?? (statusStr == 'SUCCESS');

    if (success) {
      final serverTime = (json['serverTime'] as num?)?.toInt();
      if (serverTime != null) {
        _serverClockOffsetMs = serverTime - DateTime.now().toUtc().millisecondsSinceEpoch;
      }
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
    final refType = (json['refMessageType'] as num?)?.toInt();
    final message = _mapErrorMessage(code, json['message'] as String?);
    if (_pendingLogin != null && !_pendingLogin!.isCompleted) {
      _pendingLogin!.completeError(Exception(message));
      return;
    }
    if (isAuthenticated) {
      final isInviteRef = refType == MessageType.inviteReq ||
          refType == MessageType.inviteReply ||
          refType == MessageType.inviteCancelReq;
      if (isInviteRef || _outgoingInvite != null || _incomingInvite != null) {
        _outgoingInvite = null;
        _incomingInvite = null;
        _isSubmittingInviteAction = false;
      }
      _postNotice(message);
      notifyListeners();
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
      case 'TARGET_BUSY':
        return s.errTargetBusy;
      case 'TARGET_OFFLINE':
        return s.errTargetOffline;
      case 'INVITE_ALREADY_PENDING':
        return s.errInviteAlreadyPending;
      case 'INVITE_EXPIRED':
        return s.errInviteExpired;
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
    _clearSessionState();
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
      _clearSessionState();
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
