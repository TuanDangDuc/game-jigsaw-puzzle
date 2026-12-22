package ltm.backend.network.session;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertNotNull;
import static org.junit.jupiter.api.Assertions.assertSame;
import static org.junit.jupiter.api.Assertions.assertTrue;

import java.io.IOException;
import java.net.ServerSocket;
import java.net.Socket;
import java.util.ArrayList;
import java.util.List;
import java.util.concurrent.CountDownLatch;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;
import java.util.concurrent.Future;
import java.util.concurrent.atomic.AtomicInteger;

import org.junit.jupiter.api.Test;

class SessionManagerTest {

    private static ClientSession createSession(ServerSocket listener, List<AutoCloseable> resources) throws IOException {
        Socket client = new Socket("127.0.0.1", listener.getLocalPort());
        Socket accepted = listener.accept();
        resources.add(client);
        resources.add(accepted);
        return new ClientSession(accepted);
    }

    private static void closeAll(List<AutoCloseable> resources) {
        for (AutoCloseable c : resources) {
            try {
                c.close();
            } catch (Exception ignored) {
            }
        }
    }

    @Test
    void testAuthenticateAndStatusTransitions() throws IOException {
        SessionManager manager = new SessionManager();
        List<AutoCloseable> resources = new ArrayList<>();
        try (ServerSocket listener = new ServerSocket(0)) {
            ClientSession session = createSession(listener, resources);
            manager.registerSession(session);

            assertTrue(manager.authenticateSession(session, "Alice_01", UserRole.PLAYER));
            assertTrue(session.isAuthenticated());
            assertTrue(session.getUserId().startsWith("usr_"));
            assertEquals("Alice_01", session.getNickname());
            assertEquals(UserRole.PLAYER, session.getRole());
            assertEquals(UserStatus.IDLE, session.getStatus());

            assertFalse(manager.updateUserStatus(session.getUserId(), UserStatus.IDLE));
            assertTrue(manager.updateUserStatus(session.getUserId(), UserStatus.INVITING));
            assertEquals(UserStatus.INVITING, session.getStatus());
            assertTrue(manager.updateUserStatus(session.getUserId(), UserStatus.IN_MATCH));
            assertEquals(UserStatus.IN_MATCH, session.getStatus());
            assertTrue(manager.updateUserStatus(session.getUserId(), UserStatus.IDLE));
            assertEquals(UserStatus.IDLE, session.getStatus());
        } finally {
            manager.closeAllSessions();
            closeAll(resources);
        }
    }

    @Test
    void testConcurrentDuplicateNicknameOnlyOneSucceeds() throws Exception {
        SessionManager manager = new SessionManager();
        List<AutoCloseable> resources = new ArrayList<>();
        int threadCount = 20;
        String[] variants = {"PlayerOne", "playerone", "PLAYERONE", "PlayerONE"};

        try (ServerSocket listener = new ServerSocket(0);
             ExecutorService pool = Executors.newFixedThreadPool(threadCount)) {
            List<ClientSession> sessions = new ArrayList<>(threadCount);
            for (int i = 0; i < threadCount; i++) {
                ClientSession s = createSession(listener, resources);
                manager.registerSession(s);
                sessions.add(s);
            }

            CountDownLatch startGate = new CountDownLatch(1);
            AtomicInteger successCount = new AtomicInteger();
            List<Future<?>> futures = new ArrayList<>();

            for (int i = 0; i < threadCount; i++) {
                final int idx = i;
                futures.add(pool.submit(() -> {
                    startGate.await();
                    if (manager.authenticateSession(sessions.get(idx), variants[idx % variants.length], UserRole.PLAYER)) {
                        successCount.incrementAndGet();
                    }
                    return null;
                }));
            }

            startGate.countDown();
            for (Future<?> f : futures) {
                f.get();
            }

            assertEquals(1, successCount.get());
            assertNotNull(manager.getSessionByNickname("playerone"));
        } finally {
            manager.closeAllSessions();
            closeAll(resources);
        }
    }

    @Test
    void testRemoveSessionReleasesNicknameWithoutEvictingNewOwner() throws IOException {
        SessionManager manager = new SessionManager();
        List<AutoCloseable> resources = new ArrayList<>();
        try (ServerSocket listener = new ServerSocket(0)) {
            ClientSession first = createSession(listener, resources);
            manager.registerSession(first);
            assertTrue(manager.authenticateSession(first, "Bob", UserRole.PLAYER));
            assertTrue(manager.removeSession(first));
            assertFalse(manager.removeSession(first));

            ClientSession second = createSession(listener, resources);
            manager.registerSession(second);
            assertTrue(manager.authenticateSession(second, "bob", UserRole.PLAYER));
            assertSame(second, manager.getSessionByNickname("BOB"));

            // Calling removeSession on the stale first session must not evict second
            assertFalse(manager.removeSession(first));
            assertSame(second, manager.getSessionByNickname("bob"));
        } finally {
            manager.closeAllSessions();
            closeAll(resources);
        }
    }
}
