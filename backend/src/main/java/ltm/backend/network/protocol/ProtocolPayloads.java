package ltm.backend.network.protocol;

import java.util.List;

import com.fasterxml.jackson.annotation.JsonInclude;

public final class ProtocolPayloads {
    private ProtocolPayloads() {}

    public record LoginReq(String nickname, String role) {}

    @JsonInclude(JsonInclude.Include.NON_NULL)
    public record LoginRes(
            boolean success,
            String playerId,
            String nickname,
            String role,
            long serverTime,
            String message) {

        public static LoginRes ok(String playerId, String nickname, String role, long serverTime) {
            return new LoginRes(true, playerId, nickname, role, serverTime, "Login successful");
        }

        public static LoginRes fail(long serverTime, String message) {
            return new LoginRes(false, null, null, null, serverTime, message);
        }
    }

    @JsonInclude(JsonInclude.Include.NON_NULL)
    public record ErrorRes(
            String code,
            String message,
            Integer refMessageType,
            long timestamp) {}

    public record PlayerInfo(String playerId, String nickname, String status) {}

    public record PlayerListSync(List<PlayerInfo> players, long timestamp) {}

    public record MatchSummary(
            String matchId,
            String player1Nickname,
            String player2Nickname,
            int player1Locked,
            int player2Locked,
            int totalPieces,
            int spectatorCount,
            long startTime) {}

    public record MatchListSync(List<MatchSummary> matches, long timestamp) {}
}
