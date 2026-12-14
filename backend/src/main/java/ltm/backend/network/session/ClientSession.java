package ltm.backend.network.session;

import java.io.BufferedInputStream;
import java.io.BufferedOutputStream;
import java.io.DataInputStream;
import java.io.DataOutputStream;
import java.io.IOException;
import java.net.Socket;
import java.util.UUID;
import java.util.concurrent.atomic.AtomicBoolean;
import lombok.Getter;
import lombok.Setter;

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

    public  void sendPacket(byte messageType, byte[] payload) throws IOException {
        byte[] data = (payload != null) ? payload : new byte[0];
        int length = 1 + data.length;

        synchronized (sendLock) {
            if (!isActive()) {
                throw new IOException("Session closed");
            }

            out.writeInt(length);
            out.writeByte(messageType);
            if (data.length > 0) {
                out.write(data);
            }
            out.flush();
        }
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
