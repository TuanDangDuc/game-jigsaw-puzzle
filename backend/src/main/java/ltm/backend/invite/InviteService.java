package ltm.backend.invite;

import java.io.IOException;
import java.util.HashMap;
import java.util.List;
import java.util.Map;
import java.util.UUID;
import java.util.concurrent.Executors;
import java.util.concurrent.ScheduledExecutorService;
import java.util.concurrent.ScheduledFuture;
import java.util.concurrent.TimeUnit;
import java.util.concurrent.locks.ReentrantLock;

import org.springframework.beans.factory.ObjectProvider;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.stereotype.Service;

import jakarta.annotation.PreDestroy;
import ltm.backend.lobby.LobbyService;
import ltm.backend.puzzle.service.MatchImageTransferService;
import ltm.backend.network.handler.PacketSender;
import ltm.backend.network.protocol.ErrorCode;
import ltm.backend.network.protocol.MessageType;
import ltm.backend.network.protocol.ProtocolPayloads.InviteCancelReq;
import ltm.backend.network.protocol.ProtocolPayloads.InviteCancelled;
import ltm.backend.network.protocol.ProtocolPayloads.InviteNotify;
import ltm.backend.network.protocol.ProtocolPayloads.InviteReply;
import ltm.backend.network.protocol.ProtocolPayloads.InviteReq;
import ltm.backend.network.protocol.ProtocolPayloads.RoomJoined;
import ltm.backend.network.protocol.ProtocolPayloads.RoomPlayerInfo;
import ltm.backend.network.session.ClientSession;
import ltm.backend.network.session.SessionManager;
import ltm.backend.network.session.UserRole;
import ltm.backend.network.session.UserStatus;

@Service
public class InviteService {
    private static final int REF_INVITE_REQ = Byte.toUnsignedInt(MessageType.INVITE_REQ);
    private static final int REF_INVITE_REPLY = Byte.toUnsignedInt(MessageType.INVITE_REPLY);
    private static final int REF_INVITE_CANCEL = Byte.toUnsignedInt(MessageType.INVITE_CANCEL_REQ);

    private final SessionManager sessionManager;
    private final PacketSender packetSender;
    private final LobbyService lobbyService;
    private final ObjectProvider<MatchImageTransferService> matchImageTransferServiceProvider;
    private final long inviteTimeoutMs;

    private final ReentrantLock inviteLock = new ReentrantLock();
    private final Map<String, PendingInvite> invitesById = new HashMap<>();
    private final Map<String, String> activeInviteIdByPlayer = new HashMap<>();
    private final ScheduledExecutorService scheduler = Executors.newSingleThreadScheduledExecutor(r -> {
        Thread t = new Thread(r, "invite-timeout-scheduler");
        t.setDaemon(true);
        return t;
    });

    public InviteService(
            SessionManager sessionManager,
            PacketSender packetSender,
            LobbyService lobbyService,
            ObjectProvider<MatchImageTransferService> matchImageTransferServiceProvider,
            @Value("${jigsaw.invite.timeout-ms:30000}") long inviteTimeoutMs) {
        this.sessionManager = sessionManager;
        this.packetSender = packetSender;
        this.lobbyService = lobbyService;
        this.matchImageTransferServiceProvider = matchImageTransferServiceProvider;
        this.inviteTimeoutMs = inviteTimeoutMs;
    }

    public void sendInvite(ClientSession sender, InviteReq req) throws IOException {
        if (req == null || isBlank(req.targetPlayerId())) {
            packetSender.sendError(sender, ErrorCode.INVALID_PACKET, "targetPlayerId is required", REF_INVITE_REQ);
            return;
        }
        if (sender.getRole() != UserRole.PLAYER) {
            packetSender.sendError(sender, ErrorCode.INVALID_PACKET, "Only PLAYER can send invites", REF_INVITE_REQ);
            return;
        }

        String senderId = sender.getUserId();
        String targetId = req.targetPlayerId().trim();
        if (senderId.equals(targetId)) {
            packetSender.sendError(sender, ErrorCode.INVALID_PACKET, "Cannot invite yourself", REF_INVITE_REQ);
            return;
        }

        ErrorCode errorCode = null;
        String errorMessage = null;
        ClientSession target = null;
        InviteNotify notify = null;

        inviteLock.lock();
        try {
            if (activeInviteIdByPlayer.containsKey(senderId) || sender.getStatus() == UserStatus.INVITING) {
                errorCode = ErrorCode.INVITE_ALREADY_PENDING;
                errorMessage = "You already have a pending invite";
            } else if (sender.getStatus() != UserStatus.IDLE || sender.getCurrentRoomId() != null) {
                errorCode = ErrorCode.TARGET_BUSY;
                errorMessage = "You are currently in a match";
            } else {
                target = sessionManager.getSessionByUserId(targetId);
                if (target == null
                        || !target.isActive()
                        || !target.isAuthenticated()
                        || target.getRole() != UserRole.PLAYER) {
                    errorCode = ErrorCode.TARGET_OFFLINE;
                    errorMessage = "Target player is offline";
                } else if (activeInviteIdByPlayer.containsKey(targetId)
                        || target.getStatus() != UserStatus.IDLE
                        || target.getCurrentRoomId() != null) {
                    errorCode = ErrorCode.TARGET_BUSY;
                    errorMessage = "Target player is busy or in a match";
                } else {
                    String inviteId = generateId("inv_");
                    long expiresAt = System.currentTimeMillis() + inviteTimeoutMs;
                    ScheduledFuture<?> task = scheduler.schedule(
                            () -> expireInvite(inviteId),
                            inviteTimeoutMs,
                            TimeUnit.MILLISECONDS);
                    PendingInvite invite = new PendingInvite(
                            inviteId,
                            senderId,
                            sender.getNickname(),
                            targetId,
                            expiresAt,
                            task);
                    invitesById.put(inviteId, invite);
                    activeInviteIdByPlayer.put(senderId, inviteId);
                    activeInviteIdByPlayer.put(targetId, inviteId);
                    sender.setStatus(UserStatus.INVITING);
                    target.setStatus(UserStatus.INVITING);
                    notify = new InviteNotify(
                            inviteId,
                            senderId,
                            sender.getNickname(),
                            expiresAt);
                }
            }
        } finally {
            inviteLock.unlock();
        }

        if (errorCode != null) {
            packetSender.sendError(sender, errorCode, errorMessage, REF_INVITE_REQ);
            return;
        }

        safeSendJson(target, MessageType.INVITE_NOTIFY, notify);
        lobbyService.broadcastPlayerList();
    }

    public void cancelInvite(ClientSession sender, InviteCancelReq req) throws IOException {
        if (req == null || (isBlank(req.inviteId()) && isBlank(req.targetPlayerId()))) {
            packetSender.sendError(
                    sender,
                    ErrorCode.INVALID_PACKET,
                    "inviteId or targetPlayerId is required",
                    REF_INVITE_CANCEL);
            return;
        }

        String senderId = sender.getUserId();
        ErrorCode errorCode = null;
        String errorMessage = null;
        ClientSession target = null;
        InviteCancelled cancelledPayload = null;

        inviteLock.lock();
        try {
            String lookupId = !isBlank(req.inviteId())
                    ? req.inviteId().trim()
                    : activeInviteIdByPlayer.get(senderId);
            PendingInvite invite = lookupId != null ? invitesById.get(lookupId) : null;
            if (invite == null) {
                errorCode = ErrorCode.INVITE_EXPIRED;
                errorMessage = "Invite does not exist or has expired";
            } else if (!invite.fromPlayerId.equals(senderId)) {
                errorCode = ErrorCode.UNAUTHORIZED;
                errorMessage = "Only the invite sender can cancel this invite";
            } else if (!isBlank(req.targetPlayerId()) && !invite.targetPlayerId.equals(req.targetPlayerId().trim())) {
                errorCode = ErrorCode.INVITE_EXPIRED;
                errorMessage = "Invite does not match target player";
            } else {
                removeInviteLocked(invite);
                target = sessionManager.getSessionByUserId(invite.targetPlayerId);
                resetToIdle(sender);
                resetToIdle(target);
                cancelledPayload = new InviteCancelled(
                        invite.inviteId,
                        invite.fromPlayerId,
                        invite.targetPlayerId,
                        "CANCELLED",
                        System.currentTimeMillis());
            }
        } finally {
            inviteLock.unlock();
        }

        if (errorCode != null) {
            packetSender.sendError(sender, errorCode, errorMessage, REF_INVITE_CANCEL);
            return;
        }

        safeSendJson(target, MessageType.INVITE_CANCELLED, cancelledPayload);
        safeSendJson(sender, MessageType.INVITE_CANCELLED, cancelledPayload);
        lobbyService.broadcastPlayerList();
    }

    public void replyInvite(ClientSession responder, InviteReply req) throws IOException {
        if (req == null || isBlank(req.inviteId())) {
            packetSender.sendError(responder, ErrorCode.INVALID_PACKET, "inviteId is required", REF_INVITE_REPLY);
            return;
        }

        String responderId = responder.getUserId();
        String inviteId = req.inviteId().trim();

        ErrorCode errorCode = null;
        String errorMessage = null;
        ClientSession sender = null;
        InviteCancelled cancelledPayload = null;
        RoomJoined roomJoinedPayload = null;
        boolean notifySenderOnly = false;

        inviteLock.lock();
        try {
            PendingInvite invite = invitesById.get(inviteId);
            if (invite == null) {
                errorCode = ErrorCode.INVITE_EXPIRED;
                errorMessage = "Invite does not exist or has expired";
            } else if (!invite.targetPlayerId.equals(responderId)) {
                errorCode = ErrorCode.UNAUTHORIZED;
                errorMessage = "You are not the recipient of this invite";
            } else {
                removeInviteLocked(invite);
                sender = sessionManager.getSessionByUserId(invite.fromPlayerId);
                long now = System.currentTimeMillis();

                if (now >= invite.expiresAt) {
                    resetToIdle(sender);
                    resetToIdle(responder);
                    errorCode = ErrorCode.INVITE_EXPIRED;
                    errorMessage = "Invite has expired";
                    cancelledPayload = new InviteCancelled(
                            invite.inviteId, invite.fromPlayerId, invite.targetPlayerId, "EXPIRED", now);
                } else if (!req.accepted()) {
                    resetToIdle(sender);
                    resetToIdle(responder);
                    cancelledPayload = new InviteCancelled(
                            invite.inviteId, invite.fromPlayerId, invite.targetPlayerId, "DECLINED", now);
                    notifySenderOnly = true;
                } else if (sender == null || !sender.isActive() || !sender.isAuthenticated()) {
                    resetToIdle(responder);
                    errorCode = ErrorCode.TARGET_OFFLINE;
                    errorMessage = "Challenger is no longer online";
                    cancelledPayload = new InviteCancelled(
                            invite.inviteId, invite.fromPlayerId, invite.targetPlayerId, "DISCONNECTED", now);
                } else {
                    String roomId = generateId("room_");
                    String matchId = generateId("match_");
                    sender.setCurrentRoomId(roomId);
                    responder.setCurrentRoomId(roomId);
                    sender.setStatus(UserStatus.IN_MATCH);
                    responder.setStatus(UserStatus.IN_MATCH);
                    roomJoinedPayload = new RoomJoined(
                            roomId,
                            matchId,
                            List.of(
                                    new RoomPlayerInfo(sender.getUserId(), sender.getNickname()),
                                    new RoomPlayerInfo(responder.getUserId(), responder.getNickname())),
                            now);
                }
            }
        } finally {
            inviteLock.unlock();
        }

        if (roomJoinedPayload != null) {
            safeSendJson(sender, MessageType.ROOM_JOINED, roomJoinedPayload);
            safeSendJson(responder, MessageType.ROOM_JOINED, roomJoinedPayload);
            final ClientSession p1 = sender;
            final ClientSession p2 = responder;
            final RoomJoined joined = roomJoinedPayload;
            matchImageTransferServiceProvider.ifAvailable(
                    service -> service.startMatchImageTransfer(joined.roomId(), joined.matchId(), p1, p2));
            lobbyService.broadcastLobbyState();
            return;
        }

        if (cancelledPayload != null) {
            if (notifySenderOnly) {
                safeSendJson(sender, MessageType.INVITE_CANCELLED, cancelledPayload);
            } else {
                safeSendJson(sender, MessageType.INVITE_CANCELLED, cancelledPayload);
                safeSendJson(responder, MessageType.INVITE_CANCELLED, cancelledPayload);
            }
            if (errorCode != null) {
                packetSender.sendError(responder, errorCode, errorMessage, REF_INVITE_REPLY);
            }
            lobbyService.broadcastPlayerList();
            return;
        }

        if (errorCode != null) {
            packetSender.sendError(responder, errorCode, errorMessage, REF_INVITE_REPLY);
        }
    }

    public void onUserDisconnected(String playerId) {
        if (playerId == null) {
            return;
        }

        ClientSession partner = null;
        InviteCancelled cancelledPayload = null;

        inviteLock.lock();
        try {
            String inviteId = activeInviteIdByPlayer.get(playerId);
            if (inviteId == null) {
                return;
            }
            PendingInvite invite = invitesById.get(inviteId);
            if (invite == null) {
                activeInviteIdByPlayer.remove(playerId, inviteId);
                return;
            }
            removeInviteLocked(invite);
            String partnerId = playerId.equals(invite.fromPlayerId)
                    ? invite.targetPlayerId
                    : invite.fromPlayerId;
            partner = sessionManager.getSessionByUserId(partnerId);
            resetToIdle(partner);
            cancelledPayload = new InviteCancelled(
                    invite.inviteId,
                    invite.fromPlayerId,
                    invite.targetPlayerId,
                    "DISCONNECTED",
                    System.currentTimeMillis());
        } finally {
            inviteLock.unlock();
        }

        safeSendJson(partner, MessageType.INVITE_CANCELLED, cancelledPayload);
    }

    private void expireInvite(String inviteId) {
        ClientSession sender = null;
        ClientSession target = null;
        InviteCancelled cancelledPayload = null;

        inviteLock.lock();
        try {
            PendingInvite invite = invitesById.get(inviteId);
            if (invite == null) {
                return;
            }
            removeInviteLocked(invite);
            sender = sessionManager.getSessionByUserId(invite.fromPlayerId);
            target = sessionManager.getSessionByUserId(invite.targetPlayerId);
            resetToIdle(sender);
            resetToIdle(target);
            cancelledPayload = new InviteCancelled(
                    invite.inviteId,
                    invite.fromPlayerId,
                    invite.targetPlayerId,
                    "EXPIRED",
                    System.currentTimeMillis());
        } finally {
            inviteLock.unlock();
        }

        safeSendJson(sender, MessageType.INVITE_CANCELLED, cancelledPayload);
        safeSendJson(target, MessageType.INVITE_CANCELLED, cancelledPayload);
        lobbyService.broadcastPlayerList();
    }

    private void removeInviteLocked(PendingInvite invite) {
        invitesById.remove(invite.inviteId, invite);
        activeInviteIdByPlayer.remove(invite.fromPlayerId, invite.inviteId);
        activeInviteIdByPlayer.remove(invite.targetPlayerId, invite.inviteId);
        if (invite.expiryTask != null) {
            invite.expiryTask.cancel(false);
        }
    }

    private void resetToIdle(ClientSession session) {
        if (session != null && session.isActive() && session.getStatus() == UserStatus.INVITING) {
            session.setStatus(UserStatus.IDLE);
        }
    }

    private void safeSendJson(ClientSession session, byte messageType, Object payload) {
        if (session == null || !session.isActive()) {
            return;
        }
        try {
            packetSender.sendJson(session, messageType, payload);
        } catch (IOException e) {
            session.close();
        }
    }

    private static String generateId(String prefix) {
        return prefix + UUID.randomUUID().toString().replace("-", "").substring(0, 8);
    }

    private static boolean isBlank(String value) {
        return value == null || value.isBlank();
    }

    @PreDestroy
    public void shutdown() {
        scheduler.shutdownNow();
    }

    private record PendingInvite(
            String inviteId,
            String fromPlayerId,
            String fromNickname,
            String targetPlayerId,
            long expiresAt,
            ScheduledFuture<?> expiryTask) {}
}
