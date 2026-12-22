package ltm.backend.network.session;

import java.io.BufferedInputStream;
import java.io.BufferedOutputStream;
import java.io.DataInputStream;
import java.io.DataOutputStream;
import java.io.IOException;
import java.net.Socket;
import java.nio.charset.StandardCharsets;
import java.util.UUID;
import java.util.concurrent.atomic.AtomicBoolean;
import lombok.Getter;
import lombok.Setter;
import ltm.backend.network.protocol.Packet;
import ltm.backend.network.protocol.PacketCodec;

@Getter
public class ClientSession implements AutoCloseable {
    private final String sessionId = UUID.randomUUID().toString();
    private final Socket socket;
    private final DataInputStream in;
    private final DataOutputStream out;

    private final Object sendLock = new Object();
    private final AtomicBoolean active = new AtomicBoolean(true);

    @Setter
    private volatile String userId;
    @Setter
    private volatile String nickname;
    @Setter
    private volatile UserRole role;
    @Setter
    private volatile UserStatus status = UserStatus.IDLE;
    @Setter
    private volatile String currentRoomId;
    private volatile long lastHeartBeatTime;

    public ClientSession(Socket socket) throws IOException {
        this.socket = socket;
        this.in = new DataInputStream(
            new BufferedInputStream(socket.getInputStream())
        );
        this.out = new DataOutputStream(
            new BufferedOutputStream(socket.getOutputStream())
        );
        this.lastHeartBeatTime = System.currentTimeMillis();
    }

    public void sendPacket(byte messageType, byte[] payload) throws IOException {
        synchronized (sendLock) {
            if (!isActive()) {
                throw new IOException("Session closed");
            }
            PacketCodec.encode(out, messageType, payload);
        }
    }

    public void sendJson(byte messageType, String json) throws IOException {
        byte[] payload = json != null ? json.getBytes(StandardCharsets.UTF_8) : new byte[0];
        sendPacket(messageType, payload);
    }

    public boolean isAuthenticated() {
        return userId != null && nickname != null && role != null;
    }

    public boolean isInLobby() {
        return isAuthenticated() && currentRoomId == null;
    }

    public  boolean isActive()  {
       return active.get() && !socket.isClosed();
    }

    public void touchHeartBeat() {
        this.lastHeartBeatTime = System.currentTimeMillis();
    }

    public String getRemoteSocketAddress() {
        return socket.getRemoteSocketAddress() != null
                ? socket.getRemoteSocketAddress().toString()
                : "unknown";
    }

    public Packet readPacket(int maxPacketSize) throws IOException {
        Packet packet = PacketCodec.decode(in, maxPacketSize);
        touchHeartBeat();
        return packet;
    }

    @Override
    public void close() {
        if (!active.compareAndSet(true, false)) {
            return;
        }
        try {
            socket.close();
        } catch (IOException ignored){}
      
    }
}
