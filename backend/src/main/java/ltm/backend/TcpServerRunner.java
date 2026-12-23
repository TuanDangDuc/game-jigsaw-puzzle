package ltm.backend;

import java.io.EOFException;
import java.io.IOException;
import java.net.ServerSocket;
import java.net.Socket;
import java.net.SocketException;
import java.util.concurrent.CountDownLatch;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.TimeUnit;

import org.springframework.beans.factory.annotation.Value;
import org.springframework.boot.CommandLineRunner;
import org.springframework.stereotype.Component;

import jakarta.annotation.PreDestroy;
import lombok.RequiredArgsConstructor;
import ltm.backend.invite.InviteService;
import ltm.backend.lobby.LobbyService;
import ltm.backend.network.handler.PacketDispatcher;
import ltm.backend.network.protocol.Packet;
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
    private final PacketDispatcher packetDispatcher;
    private final LobbyService lobbyService;
    private final InviteService inviteService;
    private final CountDownLatch readyLatch = new CountDownLatch(1);
    private volatile boolean running = false;
    private ServerSocket serverSocket;

    public int getBoundPort() {
        return serverSocket != null ? serverSocket.getLocalPort() : -1;
    }

    public boolean awaitReady(long timeout, TimeUnit unit) throws InterruptedException {
        return readyLatch.await(timeout, unit);
    }

    @Override
    public void run(String... args) {
        this.running = true;
        Thread.ofVirtual().name("tcp-acceptor").start(() -> {
            try {
                this.serverSocket = new ServerSocket(tcpPort);
                readyLatch.countDown();
                System.out.println("TCP server is listening at port " + this.serverSocket.getLocalPort());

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
                readyLatch.countDown();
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
            while (running && clientSession.isActive()) {
                Packet packet = clientSession.readPacket(maxFrameSize);
                packetDispatcher.dispatch(clientSession, packet);
            }

        } catch (EOFException e) {
            System.out.println("Client disconnected: " + clientSession.getRemoteSocketAddress());
        } catch (SocketException e) {
            System.out.println("Disconnected with " + clientSession.getRemoteSocketAddress());
        } catch (IOException e) {
            System.out.println("Read data error: " + e.getMessage());
        } finally {
            boolean wasAuthenticated = sessionManager.removeSession(clientSession);
            if (wasAuthenticated) {
                inviteService.onUserDisconnected(clientSession.getUserId());
                lobbyService.onUserDisconnected(clientSession);
            }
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
