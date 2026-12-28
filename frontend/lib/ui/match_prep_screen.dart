import 'package:flutter/material.dart';
import 'package:frontend/lobby/lobby_controller.dart';
import 'package:frontend/lobby/lobby_models.dart';
import 'package:frontend/ui/app_strings.dart';
import 'package:frontend/ui/app_theme.dart';

class MatchPrepScreen extends StatelessWidget {
  final LobbyController controller;
  final AppLang lang;
  final VoidCallback onToggleLang;

  const MatchPrepScreen({
    super.key,
    required this.controller,
    required this.lang,
    required this.onToggleLang,
  });

  @override
  Widget build(BuildContext context) {
    final s = AppStrings(lang);

    return Scaffold(
      body: PastelBackdrop(
        child: SafeArea(
          child: ListenableBuilder(
            listenable: controller,
            builder: (context, _) {
              final room = controller.activeRoom;
              final user = controller.currentUser;
              if (room == null) return const SizedBox.shrink();

              final p1 = room.players.isNotEmpty ? room.players[0] : null;
              final p2 = room.players.length > 1 ? room.players[1] : null;

              return Padding(
                padding: const EdgeInsets.fromLTRB(24, 18, 24, 24),
                child: Column(
                  children: [
                    Wrap(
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
                        Wrap(
                          crossAxisAlignment: WrapCrossAlignment.center,
                          spacing: 10,
                          children: [
                            StickerButton(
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
                              key: const Key('btn_disconnect_room'),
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
                    ),
                    Expanded(
                      child: Center(
                        child: SingleChildScrollView(
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 640),
                            child: StickerCard(
                              key: const Key('match_prep_card'),
                              padding: const EdgeInsets.all(28),
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Transform.rotate(
                                    angle: -0.09,
                                    child: Container(
                                      width: 60,
                                      height: 60,
                                      decoration: BoxDecoration(
                                        color: AppColors.mint,
                                        borderRadius: BorderRadius.circular(18),
                                        border: Border.all(color: AppColors.navy, width: 2),
                                        boxShadow: const [
                                          BoxShadow(color: AppColors.navy, offset: Offset(0, 3)),
                                        ],
                                      ),
                                      child: const Icon(
                                        Icons.extension_rounded,
                                        size: 30,
                                        color: AppColors.navy,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(height: 14),
                                  Text(s.matchPrepTitle, style: AppTheme.display(size: 28)),
                                  const SizedBox(height: 6),
                                  Text(
                                    s.matchPrepSub,
                                    textAlign: TextAlign.center,
                                    style: AppTheme.body(
                                      size: 14.5,
                                      weight: FontWeight.w600,
                                      color: AppColors.navySoft,
                                    ),
                                  ),
                                  const SizedBox(height: 16),
                                  Wrap(
                                    alignment: WrapAlignment.center,
                                    spacing: 12,
                                    runSpacing: 8,
                                    children: [
                                      StickerPill(
                                        color: AppColors.sky,
                                        tilt: -0.03,
                                        hasShadow: true,
                                        child: Text(
                                          '${s.roomLabel}: ${room.roomId}',
                                          style: AppTheme.body(size: 13, weight: FontWeight.w800),
                                        ),
                                      ),
                                      StickerPill(
                                        color: AppColors.yellow,
                                        tilt: 0.03,
                                        hasShadow: true,
                                        child: Text(
                                          '${s.matchLabel}: ${room.matchId}',
                                          style: AppTheme.body(size: 13, weight: FontWeight.w800),
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 22),
                                  Row(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      Expanded(
                                        child: _PlayerCard(
                                          player: p1,
                                          isSelf: p1 != null && p1.playerId == user?.playerId,
                                          color: AppColors.mint,
                                          tilt: -0.025,
                                          s: s,
                                        ),
                                      ),
                                      Padding(
                                        padding: const EdgeInsets.symmetric(horizontal: 12),
                                        child: Transform.rotate(
                                          angle: -0.09,
                                          child: Container(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 11,
                                              vertical: 5,
                                            ),
                                            decoration: BoxDecoration(
                                              color: AppColors.yellow,
                                              borderRadius: BorderRadius.circular(10),
                                              border: Border.all(color: AppColors.navy, width: 2),
                                              boxShadow: const [
                                                BoxShadow(
                                                  color: AppColors.navy,
                                                  offset: Offset(0, 2),
                                                ),
                                              ],
                                            ),
                                            child: Text(
                                              'VS',
                                              style: AppTheme.display(size: 18),
                                            ),
                                          ),
                                        ),
                                      ),
                                      Expanded(
                                        child: _PlayerCard(
                                          player: p2,
                                          isSelf: p2 != null && p2.playerId == user?.playerId,
                                          color: AppColors.pink,
                                          tilt: 0.025,
                                          s: s,
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 22),
                                  Container(
                                    width: double.infinity,
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 16,
                                      vertical: 14,
                                    ),
                                    decoration: BoxDecoration(
                                      color: AppColors.cream,
                                      borderRadius: BorderRadius.circular(14),
                                      border: Border.all(color: AppColors.navy, width: 2),
                                    ),
                                    child: Row(
                                      mainAxisAlignment: MainAxisAlignment.center,
                                      children: [
                                        const SizedBox(
                                          width: 16,
                                          height: 16,
                                          child: CircularProgressIndicator(
                                            strokeWidth: 2.3,
                                            valueColor: AlwaysStoppedAnimation<Color>(AppColors.navy),
                                          ),
                                        ),
                                        const SizedBox(width: 10),
                                        Flexible(
                                          child: Text(
                                            s.matchPrepWaiting,
                                            textAlign: TextAlign.center,
                                            style: AppTheme.body(size: 13.5, weight: FontWeight.w800),
                                          ),
                                        ),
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
                  ],
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

class _PlayerCard extends StatelessWidget {
  final RoomPlayerEntry? player;
  final bool isSelf;
  final Color color;
  final double tilt;
  final AppStrings s;

  const _PlayerCard({
    required this.player,
    required this.isSelf,
    required this.color,
    required this.tilt,
    required this.s,
  });

  @override
  Widget build(BuildContext context) {
    final nickname = player?.nickname ?? '...';
    final letter = nickname.isNotEmpty ? nickname[0].toUpperCase() : '?';

    return Transform.rotate(
      angle: tilt,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
        decoration: BoxDecoration(
          color: AppColors.cream,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: AppColors.navy, width: 2),
          boxShadow: const [
            BoxShadow(color: AppColors.navy, offset: Offset(0, 3)),
          ],
        ),
        child: Column(
          children: [
            Container(
              width: 44,
              height: 44,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: color,
                shape: BoxShape.circle,
                border: Border.all(color: AppColors.navy, width: 2),
              ),
              child: Text(letter, style: AppTheme.display(size: 22)),
            ),
            const SizedBox(height: 8),
            Text(
              isSelf ? '$nickname (${s.youTag})' : nickname,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: AppTheme.body(size: 14.5, weight: FontWeight.w800),
            ),
          ],
        ),
      ),
    );
  }
}
