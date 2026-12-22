package ltm.backend.network.session;

import java.util.Locale;

public enum UserRole {
    PLAYER,
    SPECTATOR;

    public static UserRole parseOrDefault(String raw) {
        if (raw == null || raw.isBlank()) {
            return PLAYER;
        }
        return UserRole.valueOf(raw.trim().toUpperCase(Locale.ROOT));
    }
}
