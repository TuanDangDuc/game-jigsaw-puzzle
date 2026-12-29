class PieceMovePayload {
  final String roomId;
  final String matchId;
  final int pieceId;
  final int targetRow;
  final int targetCol;
  final double normalizedX;
  final double normalizedY;
  final bool isDrop;
  final int clientTimestamp;

  const PieceMovePayload({
    required this.roomId,
    required this.matchId,
    required this.pieceId,
    required this.targetRow,
    required this.targetCol,
    required this.normalizedX,
    required this.normalizedY,
    required this.isDrop,
    required this.clientTimestamp,
  });

  /// Payload gửi qua SocketService.send(MessageType.pieceMove, payload.toJson()).
  /// Chứa đủ {roomId, pieceId, targetRow, targetCol} cho MockSocketService Tuần 1
  /// và {matchId, x, y, isDrop, clientTimestamp} khớp gói 0x0C PROTOCOL.md ở Tuần 2.
  Map<String, dynamic> toJson() => <String, dynamic>{
        'roomId': roomId,
        'matchId': matchId,
        'pieceId': pieceId,
        'targetRow': targetRow,
        'targetCol': targetCol,
        'x': normalizedX,
        'y': normalizedY,
        'isDrop': isDrop,
        'clientTimestamp': clientTimestamp,
      };
}
