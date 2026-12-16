package ltm.backend.lobby;

import java.util.List;

import ltm.backend.network.protocol.ProtocolPayloads.MatchSummary;

@FunctionalInterface
public interface ActiveMatchProvider {
    List<MatchSummary> getActiveMatches();
}
