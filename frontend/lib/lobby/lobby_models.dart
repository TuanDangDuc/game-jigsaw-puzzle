enum PlayerStatus {
  idle,
  inviting,
  inMatch;

  static PlayerStatus parse(String? raw) {
    switch ((raw ?? '').trim().toUpperCase()) {
      case 'INVITING':
      case 'BUSY_INVITING':
        return PlayerStatus.inviting;
      case 'IN_MATCH':
      case 'IN_GAME':
        return PlayerStatus.inMatch;
      case 'IDLE':
      case 'ONLINE':
      default:
        return PlayerStatus.idle;
    }
  }
}

class PlayerEntry {
  final String playerId;
  final String nickname;
  final PlayerStatus status;

  const PlayerEntry({
    required this.playerId,
    required this.nickname,
    required this.status,
  });

  factory PlayerEntry.fromJson(Map<String, dynamic> json) {
    final nickname = (json['nickname'] as String?) ?? (json['username'] as String?) ?? '';
    final playerId = (json['playerId'] as String?) ?? nickname;
    return PlayerEntry(
      playerId: playerId,
      nickname: nickname,
      status: PlayerStatus.parse(json['status'] as String?),
    );
  }
}

class ActiveMatchEntry {
  final String matchId;
  final String player1Nickname;
  final String player2Nickname;
  final int player1Locked;
  final int player2Locked;
  final int totalPieces;
  final int spectatorCount;
  final int startTime;

  const ActiveMatchEntry({
    required this.matchId,
    required this.player1Nickname,
    required this.player2Nickname,
    required this.player1Locked,
    required this.player2Locked,
    required this.totalPieces,
    required this.spectatorCount,
    required this.startTime,
  });

  factory ActiveMatchEntry.fromJson(Map<String, dynamic> json) {
    return ActiveMatchEntry(
      matchId: (json['matchId'] as String?) ?? (json['roomId'] as String?) ?? '',
      player1Nickname: (json['player1Nickname'] as String?) ?? '',
      player2Nickname: (json['player2Nickname'] as String?) ?? '',
      player1Locked: (json['player1Locked'] as num?)?.toInt() ?? 0,
      player2Locked: (json['player2Locked'] as num?)?.toInt() ?? 0,
      totalPieces: (json['totalPieces'] as num?)?.toInt() ?? 16,
      spectatorCount: (json['spectatorCount'] as num?)?.toInt() ?? 0,
      startTime: (json['startTime'] as num?)?.toInt() ?? 0,
    );
  }
}

class SessionUser {
  final String playerId;
  final String nickname;
  final String role;
  final String host;
  final int port;

  const SessionUser({
    required this.playerId,
    required this.nickname,
    required this.role,
    required this.host,
    required this.port,
  });
}
