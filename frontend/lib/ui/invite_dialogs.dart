import 'dart:async';

import 'package:flutter/material.dart';
import 'package:frontend/lobby/lobby_models.dart';
import 'package:frontend/ui/app_strings.dart';
import 'package:frontend/ui/app_theme.dart';

class OutgoingInviteModal extends StatelessWidget {
  final OutgoingInvite invite;
  final int Function(int expiresAtUtcMs) remainingMsProvider;
  final AppStrings s;
  final bool isSubmitting;
  final VoidCallback onCancel;
  final VoidCallback onExpired;

  const OutgoingInviteModal({
    super.key,
    required this.invite,
    required this.remainingMsProvider,
    required this.s,
    required this.isSubmitting,
    required this.onCancel,
    required this.onExpired,
  });

  @override
  Widget build(BuildContext context) {
    return _ModalBackdrop(
      key: const Key('modal_outgoing_invite'),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const _TiltedIconBadge(
            icon: Icons.hourglass_top_rounded,
            color: AppColors.yellow,
            angle: -0.11,
          ),
          const SizedBox(height: 14),
          Text(s.outInviteTitle, style: AppTheme.display(size: 24)),
          const SizedBox(height: 6),
          Text(
            s.outInviteSub(invite.targetNickname),
            textAlign: TextAlign.center,
            style: AppTheme.body(size: 14, weight: FontWeight.w700, color: AppColors.navySoft),
          ),
          const SizedBox(height: 16),
          _InviteCountdownBar(
            key: ValueKey('out_${invite.targetPlayerId}_${invite.expiresAtUtcMs}'),
            expiresAtUtcMs: invite.expiresAtUtcMs,
            remainingMsProvider: remainingMsProvider,
            onExpired: onExpired,
          ),
          const SizedBox(height: 18),
          Transform.rotate(
            angle: -0.02,
            child: StickerButton(
              key: const Key('btn_cancel_invite'),
              background: AppColors.pink,
              isLoading: isSubmitting,
              onPressed: isSubmitting ? null : onCancel,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.close_rounded, size: 17),
                  const SizedBox(width: 6),
                  Text(s.btnCancelInvite),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class IncomingInviteModal extends StatelessWidget {
  final IncomingInvite invite;
  final int Function(int expiresAtUtcMs) remainingMsProvider;
  final AppStrings s;
  final bool isSubmitting;
  final VoidCallback onAccept;
  final VoidCallback onDecline;
  final VoidCallback onExpired;

  const IncomingInviteModal({
    super.key,
    required this.invite,
    required this.remainingMsProvider,
    required this.s,
    required this.isSubmitting,
    required this.onAccept,
    required this.onDecline,
    required this.onExpired,
  });

  @override
  Widget build(BuildContext context) {
    return _ModalBackdrop(
      key: const Key('modal_incoming_invite'),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const _TiltedIconBadge(
            icon: Icons.sports_esports_rounded,
            color: AppColors.pink,
            angle: 0.1,
          ),
          const SizedBox(height: 14),
          Text(s.inInviteTitle, style: AppTheme.display(size: 24)),
          const SizedBox(height: 6),
          Text(
            s.inInviteSub(invite.fromNickname),
            textAlign: TextAlign.center,
            style: AppTheme.body(size: 14, weight: FontWeight.w700, color: AppColors.navySoft),
          ),
          const SizedBox(height: 16),
          _InviteCountdownBar(
            key: ValueKey('in_${invite.inviteId}'),
            expiresAtUtcMs: invite.expiresAtUtcMs,
            remainingMsProvider: remainingMsProvider,
            onExpired: onExpired,
          ),
          const SizedBox(height: 18),
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 12,
            runSpacing: 10,
            children: [
              Transform.rotate(
                angle: -0.03,
                child: StickerButton(
                  key: const Key('btn_accept_invite'),
                  background: AppColors.mint,
                  isLoading: isSubmitting,
                  onPressed: isSubmitting ? null : onAccept,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.check_rounded, size: 17),
                      const SizedBox(width: 6),
                      Text(s.btnAcceptInvite),
                    ],
                  ),
                ),
              ),
              Transform.rotate(
                angle: 0.03,
                child: StickerButton(
                  key: const Key('btn_decline_invite'),
                  background: AppColors.pink,
                  onPressed: isSubmitting ? null : onDecline,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.close_rounded, size: 17),
                      const SizedBox(width: 6),
                      Text(s.btnDeclineInvite),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _ModalBackdrop extends StatelessWidget {
  final Widget child;

  const _ModalBackdrop({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: AppColors.navy.withValues(alpha: 0.42),
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: StickerCard(
              padding: const EdgeInsets.all(26),
              child: child,
            ),
          ),
        ),
      ),
    );
  }
}

class _TiltedIconBadge extends StatelessWidget {
  final IconData icon;
  final Color color;
  final double angle;

  const _TiltedIconBadge({
    required this.icon,
    required this.color,
    required this.angle,
  });

  @override
  Widget build(BuildContext context) {
    return Transform.rotate(
      angle: angle,
      child: Container(
        width: 58,
        height: 58,
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: AppColors.navy, width: 2),
          boxShadow: const [
            BoxShadow(color: AppColors.navy, offset: Offset(0, 3)),
          ],
        ),
        child: Icon(icon, size: 30, color: AppColors.navy),
      ),
    );
  }
}

class _InviteCountdownBar extends StatefulWidget {
  final int expiresAtUtcMs;
  final int Function(int expiresAtUtcMs) remainingMsProvider;
  final VoidCallback onExpired;

  const _InviteCountdownBar({
    super.key,
    required this.expiresAtUtcMs,
    required this.remainingMsProvider,
    required this.onExpired,
  });

  @override
  State<_InviteCountdownBar> createState() => _InviteCountdownBarState();
}

class _InviteCountdownBarState extends State<_InviteCountdownBar> {
  Timer? _timer;
  int _remainingMs = 30000;
  int _initialMs = 30000;
  bool _expiredFired = false;

  @override
  void initState() {
    super.initState();
    _remainingMs = widget.remainingMsProvider(widget.expiresAtUtcMs);
    _initialMs = _remainingMs > 0 ? _remainingMs : 30000;
    _timer = Timer.periodic(const Duration(milliseconds: 200), (_) => _tick());
  }

  void _tick() {
    if (!mounted) return;
    final next = widget.remainingMsProvider(widget.expiresAtUtcMs);
    setState(() => _remainingMs = next);
    if (next <= 0 && !_expiredFired) {
      _expiredFired = true;
      _timer?.cancel();
      widget.onExpired();
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ratio = (_remainingMs / _initialMs).clamp(0.0, 1.0);
    final seconds = (_remainingMs / 1000).ceil();

    return Column(
      children: [
        Container(
          height: 12,
          decoration: BoxDecoration(
            color: AppColors.cream,
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: AppColors.navy, width: 2),
          ),
          clipBehavior: Clip.antiAlias,
          child: FractionallySizedBox(
            alignment: Alignment.centerLeft,
            widthFactor: ratio,
            child: Container(color: AppColors.yellow),
          ),
        ),
        const SizedBox(height: 8),
        Text(
          '${seconds}s',
          key: const Key('invite_countdown_text'),
          style: AppTheme.body(size: 14, weight: FontWeight.w800),
        ),
      ],
    );
  }
}
