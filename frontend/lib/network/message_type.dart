class MessageType {
    MessageType._();

    static const int loginReq = 0x01;
    static const int loginRes = 0x02;
    static const int errorRes = 0x03;

    static const int playerListSync = 0x04;
    static const int inviteReq = 0x05;
    static const int inviteNotify = 0x06;
    static const int inviteReply = 0x07;
    static const int roomJoined = 0x08;

    static const int gameStart = 0x09;
    static const int imageChunkReq = 0x0A;
    static const int imageChunkData = 0x0B;

    static const int pieceMove = 0x0C;
    static const int pieceMoveBroadcast = 0x0D;
    static const int pieceLocked = 0x0E;
    static const int boardStateSync = 0x0F;

    static const int matchListSync = 0x10;
    static const int spectatorJoinReq = 0x11;
    static const int spectatorJoinRes = 0x12;
    static const int gameOver = 0x13;

    static const int ping = 0x14;
    static const int pong = 0x15;

    static const int inviteCancelReq = 0x16;
    static const int inviteCancelled = 0x17;
}