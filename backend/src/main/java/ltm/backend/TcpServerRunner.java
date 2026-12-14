package ltm.backend;

import java.io.DataInputStream;
import java.io.EOFException;
import java.io.IOException;
import java.net.ServerSocket;
import java.net.Socket;
import java.net.SocketException;
import java.nio.charset.StandardCharsets;
import java.util.concurrent.ExecutorService;

import org.springframework.beans.factory.annotation.Value;
import org.springframework.boot.CommandLineRunner;
import org.springframework.stereotype.Component;

import jakarta.annotation.PreDestroy;
import lombok.RequiredArgsConstructor;
import ltm.backend.network.session.ClientSession;
import ltm.backend.network.session.SessionManager;

@Component
@RequiredArgsConstructor
public class TcpServerRunner implements CommandLineRunner {
    @Value("${jigsaw.tcp.port:9090}")
    private int tcpPort;

    @Value("${jigsaw.tcp.max-frame-size:1048576}")
    private int maxFrameSize;

    private final ExecutorService clientExecutor;
    private final SessionManager sessionManager;
    private volatile boolean running = false;
    private ServerSocket serverSocket;

    @Override
    public void run(String... args) {
        this.running = true;
        Thread.ofVirtual().name("tcp-acceptor").start(() -> {
            try {
                this.serverSocket = new ServerSocket(tcpPort);
                System.out.println("TCP server is listening at port " + tcpPort);

                while (running) {
                    Socket client = this.serverSocket.accept();
                    ClientSession session = new ClientSession(client);
                    sessionManager.registerSession(session);
                    System.out.printf("Device connected: %s (sessionId=%s, active=%d)%n",
                            session.getRemoteSocketAddress(),
                            session.getSessionId(),
                            sessionManager.getActiveSessionCount());
                    clientExecutor.submit(() -> handleClient(session));
                }
            } catch (IOException e) {
                if (running) {
                    e.printStackTrace();
                } else {
                    System.out.println("TCP server stopped cleanly");
                }
            }
        });
    }

    private void handleClient(ClientSession clientSession) {
        try {
            DataInputStream in = clientSession.getIn();

            while (running && clientSession.isActive()) {
                int length = in.readInt();
                if (length < 1 || length > maxFrameSize) {
                    System.out.println("Invalid packet, length=" + length);
                    break;
                }

                byte messageType = in.readByte();
                byte[] payload = new byte[length - 1];
                in.readFully(payload);
                clientSession.touchHeartBeat();

                String text = new String(payload, StandardCharsets.UTF_8);
                System.out.printf("Receive from %s | type=0x%02X | payload=%s%n",
                        clientSession.getRemoteSocketAddress(), messageType, text);
            }
        } catch (EOFException e) {
            System.out.println("Client disconnected: " + clientSession.getRemoteSocketAddress());
        } catch (SocketException e) {
            System.out.println("Disconnected with " + clientSession.getRemoteSocketAddress());
        } catch (IOException e) {
            System.out.println("Read data error: " + e.getMessage());
        } finally {
            sessionManager.removeSession(clientSession);
            System.out.printf("Cleaned up session %s (active=%d)%n",
                    clientSession.getSessionId(),
                    sessionManager.getActiveSessionCount());
        }
    }

    @PreDestroy
    public void shutdown() {
        System.out.println("Shutting down TCP server...");
        running = false;

        try {
            if (serverSocket != null && !serverSocket.isClosed()) {
                serverSocket.close();
            }
        } catch (IOException e) {
            e.printStackTrace();
        }

        sessionManager.closeAllSessions();

        if (clientExecutor != null) {
            clientExecutor.close();
        }
    }
}
