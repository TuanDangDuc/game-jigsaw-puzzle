package ltm.backend.network.protocol;

public final class MessageType {
    private MessageType() {}

    public static final byte LOGIN_REQ = 0x01;
    public static final byte LOGIN_RES = 0x02;
    public static final byte ERROR_RES = 0x03;

    public static final byte PLAYER_LIST_SYNC = 0x04;
    public static final byte INVITE_REQ = 0x05;
    public static final byte INVITE_NOTIFY = 0x06;
    public static final byte INVITE_REPLY = 0x07;
    public static final byte ROOM_JOINED = 0x08;

    public static final byte GAME_START = 0x09;
    public static final byte IMAGE_CHUNK_REQ = 0x0A;
    public static final byte IMAGE_CHUNK_DATA = 0x0B;

    public static final byte PIECE_MOVE = 0x0C;
    public static final byte PIECE_MOVE_BROADCAST = 0x0D;
    public static final byte PIECE_LOCKED = 0x0E;
    public static final byte BOARD_STATE_SYNC = 0x0F;

    public static final byte MATCH_LIST_SYNC = 0x10;
    public static final byte SPECTATOR_JOIN_REQ = 0x11;
    public static final byte SPECTATOR_JOIN_RES = 0x12;
    public static final byte GAME_OVER = 0x13;

    public static final byte PING = 0x14;
    public static final byte PONG = 0x15;

    public static final byte INVITE_CANCEL_REQ = 0x16;
    public static final byte INVITE_CANCELLED = 0x17;
    public static final byte CLIENT_READY = 0x18;
}
