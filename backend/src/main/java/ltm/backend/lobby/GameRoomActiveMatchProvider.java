package ltm.backend.lobby;

import java.util.List;

import org.springframework.stereotype.Component;

import lombok.RequiredArgsConstructor;
import ltm.backend.network.protocol.ProtocolPayloads.MatchSummary;
import ltm.backend.puzzle.service.GameRoomManager;

@Component
@RequiredArgsConstructor
public class GameRoomActiveMatchProvider implements ActiveMatchProvider {
    private final GameRoomManager gameRoomManager;

    @Override
    public List<MatchSummary> getActiveMatches() {
        return gameRoomManager.getAllActiveRooms().stream()
                .map(room -> new MatchSummary(
                        room.getMatchId(),
                        room.getPlayer1Board().getNickname(),
                        room.getPlayer2Board().getNickname(),
                        room.getPlayer1Board().getLockedCount(),
                        room.getPlayer2Board().getLockedCount(),
                        room.getPuzzleDefinition().getTotalPieces(),
                        room.getSpectatorCount(),
                        room.getStartTimeMillis()))
                .toList();
    }
}
