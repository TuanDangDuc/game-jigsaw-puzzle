import 'package:flutter/material.dart';
import 'package:frontend/lobby/lobby_controller.dart';
import 'package:frontend/lobby/lobby_models.dart';
import 'package:frontend/ui/app_strings.dart';
import 'package:frontend/ui/app_theme.dart';
import 'package:frontend/ui/invite_dialogs.dart';

class LobbyShell extends StatefulWidget {
  final LobbyController controller;
  final AppLang lang;
  final VoidCallback onToggleLang;
  final ValueChanged<PlayerEntry>? onInvitePlayer;
  final ValueChanged<ActiveMatchEntry>? onWatchMatch;

  const LobbyShell({
    super.key,
    required this.controller,
    required this.lang,
    required this.onToggleLang,
    this.onInvitePlayer,
    this.onWatchMatch,
  });

  @override
  State<LobbyShell> createState() => _LobbyShellState();
}

class _LobbyShellState extends State<LobbyShell> {
  int _tabIndex = 0;
  int _lastNoticeVersion = 0;

  @override
  void initState() {
    super.initState();
    _lastNoticeVersion = widget.controller.lobbyNoticeVersion;
    widget.controller.addListener(_onControllerChanged);
  }

  @override
  void didUpdateWidget(covariant LobbyShell oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_onControllerChanged);
      _lastNoticeVersion = widget.controller.lobbyNoticeVersion;
      widget.controller.addListener(_onControllerChanged);
    }
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onControllerChanged);
    super.dispose();
  }

  void _onControllerChanged() {
    if (!mounted) return;
    final version = widget.controller.lobbyNoticeVersion;
    final notice = widget.controller.lobbyNotice;
    if (version != _lastNoticeVersion && notice != null) {
      _lastNoticeVersion = version;
      widget.controller.clearLobbyNotice();
      _showNotice(notice);
    }
  }

  void _showNotice(String message) {
    ScaffoldMessenger.of(context)
      ..removeCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message, style: AppTheme.body(color: Colors.white)),
          backgroundColor: AppColors.navy,
          behavior: SnackBarBehavior.floating,
          duration: const Duration(seconds: 3),
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings(widget.lang);

    return Scaffold(
      body: ListenableBuilder(
        listenable: widget.controller,
        builder: (context, _) {
          final outgoing = widget.controller.outgoingInvite;
          final incoming = widget.controller.incomingInvite;

          return Stack(
            children: [
              PastelBackdrop(
                child: SafeArea(
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 1280),
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(24, 18, 24, 24),
                        child: Column(
                          children: [
                            _TopBar(
                              controller: widget.controller,
                              s: s,
                              tabIndex: _tabIndex,
                              onSelectTab: (idx) => setState(() => _tabIndex = idx),
                              onToggleLang: widget.onToggleLang,
                            ),
                            const SizedBox(height: 20),
                            Expanded(
                              child: IndexedStack(
                                index: _tabIndex,
                                children: [
                                  _LobbySplitView(
                                    controller: widget.controller,
                                    s: s,
                                    onInvite: (player) {
                                      if (widget.onInvitePlayer != null) {
                                        widget.onInvitePlayer!(player);
                                      } else {
                                        widget.controller.sendInvite(player, widget.lang);
                                      }
                                    },
                                    onWatch: (match) {
                                      if (widget.onWatchMatch != null) {
                                        widget.onWatchMatch!(match);
                                      } else {
                                        _showNotice(s.watchNotice(match.matchId));
                                      }
                                    },
                                  ),
                                  _MatchHistoryPlaceholder(s: s),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              if (outgoing != null)
                Positioned.fill(
                  child: OutgoingInviteModal(
                    invite: outgoing,
                    remainingMsProvider: widget.controller.remainingMsFor,
                    s: s,
                    isSubmitting: widget.controller.isSubmittingInviteAction,
                    onCancel: () => widget.controller.cancelOutgoingInvite(widget.lang),
                    onExpired: () => widget.controller.handleLocalInviteExpired(widget.lang),
                  ),
                )
              else if (incoming != null)
                Positioned.fill(
                  child: IncomingInviteModal(
                    invite: incoming,
                    remainingMsProvider: widget.controller.remainingMsFor,
                    s: s,
                    isSubmitting: widget.controller.isSubmittingInviteAction,
                    onAccept: () => widget.controller.replyToIncomingInvite(true, widget.lang),
                    onDecline: () => widget.controller.replyToIncomingInvite(false, widget.lang),
                    onExpired: () => widget.controller.handleLocalInviteExpired(widget.lang),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

class _TopBar extends StatelessWidget {
  final LobbyController controller;
  final AppStrings s;
  final int tabIndex;
  final ValueChanged<int> onSelectTab;
  final VoidCallback onToggleLang;

  const _TopBar({
    required this.controller,
    required this.s,
    required this.tabIndex,
    required this.onSelectTab,
    required this.onToggleLang,
  });

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final user = controller.currentUser;
        final nick = user?.nickname ?? '';
        final initial = nick.isNotEmpty ? nick[0].toUpperCase() : '?';
        final endpoint = user != null ? '${user.host}:${user.port}' : '';

        return Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 16,
          runSpacing: 12,
          children: [
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const PuzzleLogoIcon(size: 34),
                const SizedBox(width: 10),
                Text(s.appTitle, style: AppTheme.display(size: 24)),
              ],
            ),
            _NavPillGroup(
              tabIndex: tabIndex,
              s: s,
              onSelectTab: onSelectTab,
            ),
            Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 10,
              runSpacing: 8,
              children: [
                StickerPill(
                  color: AppColors.card,
                  padding: const EdgeInsets.fromLTRB(6, 5, 12, 5),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _AvatarCircle(letter: initial, color: AppColors.yellow, size: 28),
                      const SizedBox(width: 8),
                      Text(nick, style: AppTheme.body(size: 13.5, weight: FontWeight.w800)),
                      const SizedBox(width: 8),
                      Container(
                        width: 8,
                        height: 8,
                        decoration: BoxDecoration(
                          color: const Color(0xFF22C55E),
                          shape: BoxShape.circle,
                          border: Border.all(color: AppColors.navy, width: 1),
                        ),
                      ),
                      if (endpoint.isNotEmpty) ...[
                        const SizedBox(width: 6),
                        Text(
                          endpoint,
                          style: AppTheme.body(
                            size: 12,
                            weight: FontWeight.w700,
                            color: AppColors.navySoft,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                StickerButton(
                  key: const Key('btn_lang_shell'),
                  compact: true,
                  onPressed: onToggleLang,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.language_rounded, size: 16),
                      const SizedBox(width: 6),
                      Text(s.langLabel),
                    ],
                  ),
                ),
                StickerButton(
                  key: const Key('btn_disconnect'),
                  compact: true,
                  background: AppColors.pink,
                  onPressed: controller.disconnect,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.power_settings_new_rounded, size: 16),
                      const SizedBox(width: 6),
                      Text(s.btnDisconnect),
                    ],
                  ),
                ),
              ],
            ),
          ],
        );
      },
    );
  }
}

class _NavPillGroup extends StatelessWidget {
  final int tabIndex;
  final AppStrings s;
  final ValueChanged<int> onSelectTab;

  const _NavPillGroup({
    required this.tabIndex,
    required this.s,
    required this.onSelectTab,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: AppColors.navy, width: 2),
        boxShadow: const [
          BoxShadow(color: AppColors.navy, offset: Offset(0, 3)),
        ],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _TabPill(
            key: const Key('tab_lobby'),
            active: tabIndex == 0,
            icon: Icons.home_rounded,
            label: s.tabLobby,
            onTap: () => onSelectTab(0),
          ),
          const SizedBox(width: 4),
          _TabPill(
            key: const Key('tab_history'),
            active: tabIndex == 1,
            icon: Icons.emoji_events_rounded,
            label: s.tabHistory,
            onTap: () => onSelectTab(1),
          ),
        ],
      ),
    );
  }
}

class _TabPill extends StatelessWidget {
  final bool active;
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  const _TabPill({
    super.key,
    required this.active,
    required this.icon,
    required this.label,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(999),
        child: Ink(
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
          decoration: BoxDecoration(
            color: active ? AppColors.yellow : Colors.transparent,
            borderRadius: BorderRadius.circular(999),
            border: active ? Border.all(color: AppColors.navy, width: 1.5) : null,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 17, color: active ? AppColors.navy : AppColors.navySoft),
              const SizedBox(width: 6),
              Text(
                label,
                style: AppTheme.body(
                  size: 14,
                  weight: FontWeight.w800,
                  color: active ? AppColors.navy : AppColors.navySoft,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _LobbySplitView extends StatelessWidget {
  final LobbyController controller;
  final AppStrings s;
  final ValueChanged<PlayerEntry> onInvite;
  final ValueChanged<ActiveMatchEntry> onWatch;

  const _LobbySplitView({
    required this.controller,
    required this.s,
    required this.onInvite,
    required this.onWatch,
  });

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final playersPanel = _PlayersPanel(
          players: controller.players,
          currentUser: controller.currentUser,
          inviteLocked: controller.hasPendingInviteOrRoom,
          s: s,
          onInvite: onInvite,
        );
        final matchesPanel = _MatchesPanel(
          matches: controller.matches,
          s: s,
          onWatch: onWatch,
        );

        return LayoutBuilder(
          builder: (context, constraints) {
            if (constraints.maxWidth >= 820) {
              return Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(child: playersPanel),
                  const SizedBox(width: 22),
                  Expanded(child: matchesPanel),
                ],
              );
            }
            return Column(
              children: [
                Expanded(child: playersPanel),
                const SizedBox(height: 16),
                Expanded(child: matchesPanel),
              ],
            );
          },
        );
      },
    );
  }
}

class _PlayersPanel extends StatelessWidget {
  final List<PlayerEntry> players;
  final SessionUser? currentUser;
  final bool inviteLocked;
  final AppStrings s;
  final ValueChanged<PlayerEntry> onInvite;

  const _PlayersPanel({
    required this.players,
    required this.currentUser,
    required this.inviteLocked,
    required this.s,
    required this.onInvite,
  });

  @override
  Widget build(BuildContext context) {
    return StickerCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _PanelHeader(
            icon: Icons.groups_rounded,
            title: s.onlinePlayers,
            subtitle: s.onlineSub,
            count: players.length,
          ),
          const SizedBox(height: 14),
          Expanded(
            child: players.isEmpty
                ? _EmptyState(icon: Icons.person_search_rounded, text: s.emptyPlayers)
                : ListView.separated(
                    itemCount: players.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 10),
                    itemBuilder: (context, index) {
                      final p = players[index];
                      final isSelf = currentUser != null &&
                          (p.playerId == currentUser!.playerId || p.nickname == currentUser!.nickname);
                      return _PlayerTile(
                        player: p,
                        isSelf: isSelf,
                        inviteLocked: inviteLocked,
                        s: s,
                        onInvite: () => onInvite(p),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}

class _PlayerTile extends StatelessWidget {
  final PlayerEntry player;
  final bool isSelf;
  final bool inviteLocked;
  final AppStrings s;
  final VoidCallback onInvite;

  const _PlayerTile({
    required this.player,
    required this.isSelf,
    required this.inviteLocked,
    required this.s,
    required this.onInvite,
  });

  static const List<Color> _avatarPalette = [
    AppColors.yellow,
    AppColors.mint,
    AppColors.sky,
    AppColors.pink,
  ];

  @override
  Widget build(BuildContext context) {
    final (badgeColor, badgeText) = switch (player.status) {
      PlayerStatus.idle => (AppColors.mint, s.statusIdle),
      PlayerStatus.inviting => (AppColors.yellow, s.statusInviting),
      PlayerStatus.inMatch => (AppColors.pink, s.statusInMatch),
    };
    final canInvite = !isSelf && !inviteLocked && player.status == PlayerStatus.idle;
    final letter = player.nickname.isNotEmpty ? player.nickname[0].toUpperCase() : '?';
    final avatarColor = _avatarPalette[player.nickname.hashCode.abs() % _avatarPalette.length];

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
      decoration: BoxDecoration(
        color: AppColors.cream,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.navy, width: 2),
      ),
      child: Row(
        children: [
          _AvatarCircle(letter: letter, color: avatarColor, size: 34),
          const SizedBox(width: 11),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  isSelf ? '${player.nickname} (${s.youTag})' : player.nickname,
                  overflow: TextOverflow.ellipsis,
                  style: AppTheme.body(size: 15, weight: FontWeight.w800),
                ),
                Text(
                  player.playerId,
                  overflow: TextOverflow.ellipsis,
                  style: AppTheme.body(
                    size: 12,
                    weight: FontWeight.w600,
                    color: AppColors.navySoft,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          StickerPill(
            color: badgeColor,
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            child: Text(badgeText, style: AppTheme.body(size: 12, weight: FontWeight.w800)),
          ),
          const SizedBox(width: 8),
          StickerButton(
            key: Key('invite_btn_${player.playerId}'),
            compact: true,
            background: AppColors.yellow,
            onPressed: canInvite ? onInvite : null,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.sports_esports_rounded, size: 15),
                const SizedBox(width: 5),
                Text(s.btnChallenge),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _MatchesPanel extends StatelessWidget {
  final List<ActiveMatchEntry> matches;
  final AppStrings s;
  final ValueChanged<ActiveMatchEntry> onWatch;

  const _MatchesPanel({
    required this.matches,
    required this.s,
    required this.onWatch,
  });

  @override
  Widget build(BuildContext context) {
    return StickerCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _PanelHeader(
            icon: Icons.local_fire_department_rounded,
            title: s.activeMatches,
            subtitle: s.matchesSub,
            count: matches.length,
          ),
          const SizedBox(height: 14),
          Expanded(
            child: matches.isEmpty
                ? _EmptyState(icon: Icons.extension_off_rounded, text: s.emptyMatches)
                : ListView.separated(
                    itemCount: matches.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 10),
                    itemBuilder: (context, index) => _MatchTile(
                      match: matches[index],
                      s: s,
                      onWatch: () => onWatch(matches[index]),
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}

class _MatchTile extends StatelessWidget {
  final ActiveMatchEntry match;
  final AppStrings s;
  final VoidCallback onWatch;

  const _MatchTile({
    required this.match,
    required this.s,
    required this.onWatch,
  });

  @override
  Widget build(BuildContext context) {
    final total = match.totalPieces > 0 ? match.totalPieces : 1;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.cream,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.navy, width: 2),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Wrap(
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 8,
                  runSpacing: 4,
                  children: [
                    Text(match.player1Nickname, style: AppTheme.display(size: 18)),
                    Transform.rotate(
                      angle: -0.08,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                        decoration: BoxDecoration(
                          color: AppColors.yellow,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: AppColors.navy, width: 1.5),
                        ),
                        child: Text('VS', style: AppTheme.body(size: 11.5, weight: FontWeight.w800)),
                      ),
                    ),
                    Text(match.player2Nickname, style: AppTheme.display(size: 18)),
                  ],
                ),
              ),
              Text(
                match.matchId,
                style: AppTheme.body(size: 12, weight: FontWeight.w700, color: AppColors.navySoft),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: _MiniProgress(
                  label: match.player1Nickname,
                  locked: match.player1Locked,
                  total: total,
                  color: AppColors.mint,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _MiniProgress(
                  label: match.player2Nickname,
                  locked: match.player2Locked,
                  total: total,
                  color: AppColors.pink,
                ),
              ),
            ],
          ),
          const SizedBox(height: 11),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              StickerPill(
                color: AppColors.card,
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.visibility_rounded, size: 15, color: AppColors.navy),
                    const SizedBox(width: 5),
                    Text(
                      '${match.spectatorCount} ${s.spectatorsLabel}',
                      style: AppTheme.body(size: 12.5, weight: FontWeight.w800),
                    ),
                  ],
                ),
              ),
              StickerButton(
                key: Key('watch_btn_${match.matchId}'),
                compact: true,
                background: AppColors.sky,
                onPressed: onWatch,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.visibility_rounded, size: 15),
                    const SizedBox(width: 5),
                    Text(s.btnWatch),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _MiniProgress extends StatelessWidget {
  final String label;
  final int locked;
  final int total;
  final Color color;

  const _MiniProgress({
    required this.label,
    required this.locked,
    required this.total,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    final ratio = (locked / total).clamp(0.0, 1.0);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Flexible(
              child: Text(
                label,
                overflow: TextOverflow.ellipsis,
                style: AppTheme.body(size: 12, weight: FontWeight.w800),
              ),
            ),
            Text('$locked/$total', style: AppTheme.body(size: 12, weight: FontWeight.w800)),
          ],
        ),
        const SizedBox(height: 4),
        Container(
          height: 10,
          decoration: BoxDecoration(
            color: AppColors.card,
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: AppColors.navy, width: 1.5),
          ),
          clipBehavior: Clip.antiAlias,
          child: FractionallySizedBox(
            alignment: Alignment.centerLeft,
            widthFactor: ratio,
            child: Container(color: color),
          ),
        ),
      ],
    );
  }
}

class _MatchHistoryPlaceholder extends StatelessWidget {
  final AppStrings s;

  const _MatchHistoryPlaceholder({required this.s});

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.topCenter,
      child: StickerCard(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const Icon(Icons.history_rounded, size: 26, color: AppColors.navy),
                const SizedBox(width: 10),
                Text(s.historyTitle, style: AppTheme.display(size: 24)),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              s.historySubtitle,
              style: AppTheme.body(size: 13.5, weight: FontWeight.w600, color: AppColors.navySoft),
            ),
            const SizedBox(height: 22),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 28),
              decoration: BoxDecoration(
                color: AppColors.cream,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: AppColors.navy, width: 2),
              ),
              child: Column(
                children: [
                  Transform.rotate(
                    angle: -0.08,
                    child: Container(
                      width: 56,
                      height: 56,
                      decoration: BoxDecoration(
                        color: AppColors.yellow,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: AppColors.navy, width: 2),
                        boxShadow: const [BoxShadow(color: AppColors.navy, offset: Offset(0, 3))],
                      ),
                      child: const Icon(Icons.construction_rounded, size: 28, color: AppColors.navy),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    s.historyPlaceholderNote,
                    textAlign: TextAlign.center,
                    style: AppTheme.body(size: 14.5, weight: FontWeight.w700),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PanelHeader extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final int count;

  const _PanelHeader({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.count,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(icon, size: 22, color: AppColors.navy),
            const SizedBox(width: 8),
            Flexible(child: Text(title, style: AppTheme.display(size: 22))),
            const SizedBox(width: 10),
            StickerPill(
              color: AppColors.yellow,
              tilt: -0.07,
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
              child: Text('$count', style: AppTheme.body(size: 13, weight: FontWeight.w800)),
            ),
          ],
        ),
        const SizedBox(height: 4),
        Text(
          subtitle,
          style: AppTheme.body(size: 13, weight: FontWeight.w600, color: AppColors.navySoft),
        ),
      ],
    );
  }
}

class _EmptyState extends StatelessWidget {
  final IconData icon;
  final String text;

  const _EmptyState({required this.icon, required this.text});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 38, color: AppColors.navySoft.withValues(alpha: 0.6)),
          const SizedBox(height: 10),
          Text(
            text,
            textAlign: TextAlign.center,
            style: AppTheme.body(size: 14, weight: FontWeight.w700, color: AppColors.navySoft),
          ),
        ],
      ),
    );
  }
}

class _AvatarCircle extends StatelessWidget {
  final String letter;
  final Color color;
  final double size;

  const _AvatarCircle({
    required this.letter,
    required this.color,
    required this.size,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: color,
        shape: BoxShape.circle,
        border: Border.all(color: AppColors.navy, width: 1.5),
      ),
      child: Text(
        letter,
        style: AppTheme.display(size: size * 0.48),
      ),
    );
  }
}
