import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:frontend/lobby/lobby_controller.dart';
import 'package:frontend/ui/app_strings.dart';
import 'package:frontend/ui/app_theme.dart';

class ConnectScreen extends StatefulWidget {
  final LobbyController controller;
  final AppLang lang;
  final VoidCallback onToggleLang;

  const ConnectScreen({
    super.key,
    required this.controller,
    required this.lang,
    required this.onToggleLang,
  });

  @override
  State<ConnectScreen> createState() => _ConnectScreenState();
}

class _ConnectScreenState extends State<ConnectScreen> {
  final TextEditingController _ipCtrl = TextEditingController();
  final TextEditingController _portCtrl = TextEditingController(text: '9090');
  final TextEditingController _nickCtrl = TextEditingController();
  bool _userEdited = false;

  @override
  void initState() {
    super.initState();
    _loadSaved();
  }

  Future<void> _loadSaved() async {
    final saved = await widget.controller.loadSavedSettings();
    if (!mounted || _userEdited) return;
    if (saved.host.isNotEmpty) _ipCtrl.text = saved.host;
    if (saved.port.isNotEmpty) _portCtrl.text = saved.port;
    if (saved.nickname.isNotEmpty) _nickCtrl.text = saved.nickname;
  }

  @override
  void dispose() {
    _ipCtrl.dispose();
    _portCtrl.dispose();
    _nickCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final s = AppStrings(widget.lang);
    final ipErr = LobbyController.validateHost(_ipCtrl.text, s);
    if (ipErr != null) {
      widget.controller.setError(ipErr);
      return;
    }
    final portErr = LobbyController.validatePort(_portCtrl.text, s);
    if (portErr != null) {
      widget.controller.setError(portErr);
      return;
    }
    final nickErr = LobbyController.validateNickname(_nickCtrl.text, s);
    if (nickErr != null) {
      widget.controller.setError(nickErr);
      return;
    }

    await widget.controller.connectAndLogin(
      host: _ipCtrl.text.trim(),
      port: int.parse(_portCtrl.text.trim()),
      nickname: _nickCtrl.text.trim(),
      lang: widget.lang,
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings(widget.lang);

    return Scaffold(
      body: PastelBackdrop(
        child: SafeArea(
          child: Stack(
            children: [
              Center(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(20, 24, 20, 24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _HeroHeader(s: s),
                      const SizedBox(height: 16),
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 470),
                        child: ListenableBuilder(
                          listenable: widget.controller,
                          builder: (context, _) {
                            final connecting = widget.controller.isConnecting;
                            final err = widget.controller.errorMessage;
                            return StickerCard(
                              padding: const EdgeInsets.all(22),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  Text(
                                    s.connectTitle,
                                    style: AppTheme.display(size: 24),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    s.connectSubtitle,
                                    style: AppTheme.body(
                                      size: 13.5,
                                      weight: FontWeight.w600,
                                      color: AppColors.navySoft,
                                    ),
                                  ),
                                  const SizedBox(height: 14),
                                  Row(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Expanded(
                                        flex: 7,
                                        child: _LabeledField(
                                          label: s.labelIp,
                                          child: TextField(
                                            key: const Key('input_server_ip'),
                                            controller: _ipCtrl,
                                            enabled: !connecting,
                                            textInputAction: TextInputAction.next,
                                            onChanged: (_) => _userEdited = true,
                                            decoration: InputDecoration(
                                              hintText: s.hintIp,
                                            ),
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 12),
                                      Expanded(
                                        flex: 4,
                                        child: _LabeledField(
                                          label: s.labelPort,
                                          child: TextField(
                                            key: const Key('input_port'),
                                            controller: _portCtrl,
                                            enabled: !connecting,
                                            keyboardType: TextInputType.number,
                                            inputFormatters: [
                                              FilteringTextInputFormatter.digitsOnly,
                                            ],
                                            textInputAction: TextInputAction.next,
                                            onChanged: (_) => _userEdited = true,
                                            decoration: InputDecoration(
                                              hintText: s.hintPort,
                                            ),
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 14),
                                  _LabeledField(
                                    label: s.labelNick,
                                    child: TextField(
                                      key: const Key('input_nickname'),
                                      controller: _nickCtrl,
                                      enabled: !connecting,
                                      textInputAction: TextInputAction.done,
                                      onChanged: (_) => _userEdited = true,
                                      onSubmitted: (_) => _submit(),
                                      decoration: InputDecoration(
                                        hintText: s.hintNick,
                                      ),
                                    ),
                                  ),
                                  if (err != null) ...[
                                    const SizedBox(height: 14),
                                    Container(
                                      key: const Key('connect_error_banner'),
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 13,
                                        vertical: 10,
                                      ),
                                      decoration: BoxDecoration(
                                        color: AppColors.errorBg,
                                        borderRadius: BorderRadius.circular(14),
                                        border: Border.all(
                                          color: AppColors.navy,
                                          width: 2,
                                        ),
                                      ),
                                      child: Row(
                                        children: [
                                          const Icon(
                                            Icons.warning_amber_rounded,
                                            color: AppColors.errorInk,
                                            size: 20,
                                          ),
                                          const SizedBox(width: 8),
                                          Expanded(
                                            child: Text(
                                              err,
                                              style: AppTheme.body(
                                                size: 13.5,
                                                weight: FontWeight.w700,
                                                color: AppColors.errorInk,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                  const SizedBox(height: 18),
                                  StickerButton(
                                    key: const Key('btn_connect'),
                                    onPressed: connecting ? null : _submit,
                                    isLoading: connecting,
                                    fullWidth: true,
                                    background: AppColors.navy,
                                    foreground: Colors.white,
                                    child: Text(
                                      connecting ? s.connecting : s.btnConnect,
                                    ),
                                  ),
                                  const SizedBox(height: 10),
                                  Text(
                                    s.savedHint,
                                    textAlign: TextAlign.center,
                                    style: AppTheme.body(
                                      size: 12.5,
                                      weight: FontWeight.w700,
                                      color: AppColors.navySoft,
                                    ),
                                  ),
                                ],
                              ),
                            );
                          },
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              Positioned(
                top: 16,
                right: 20,
                child: StickerButton(
                  key: const Key('btn_lang_connect'),
                  compact: true,
                  onPressed: widget.onToggleLang,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.language_rounded, size: 16),
                      const SizedBox(width: 6),
                      Text(s.langLabel),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _HeroHeader extends StatelessWidget {
  final AppStrings s;

  const _HeroHeader({required this.s});

  @override
  Widget build(BuildContext context) {
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 620),
      child: Column(
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const PuzzleLogoIcon(size: 38),
              const SizedBox(width: 12),
              Text(s.appTitle, style: AppTheme.display(size: 38)),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            s.heroSub,
            textAlign: TextAlign.center,
            style: AppTheme.body(
              size: 14.5,
              weight: FontWeight.w600,
              color: AppColors.navySoft,
              height: 1.45,
            ),
          ),
          const SizedBox(height: 12),
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 14,
            runSpacing: 8,
            children: [
              StickerPill(
                color: AppColors.mint,
                tilt: -0.052,
                hasShadow: true,
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                child: _PillContent(icon: Icons.extension_rounded, label: s.pillPlay),
              ),
              StickerPill(
                color: AppColors.sky,
                tilt: 0.018,
                hasShadow: true,
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                child: _PillContent(icon: Icons.bolt_rounded, label: s.pillRealtime),
              ),
              StickerPill(
                color: AppColors.pink,
                tilt: 0.052,
                hasShadow: true,
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                child: _PillContent(icon: Icons.visibility_rounded, label: s.pillSpectate),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _PillContent extends StatelessWidget {
  final IconData icon;
  final String label;

  const _PillContent({required this.icon, required this.label});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 16, color: AppColors.navy),
        const SizedBox(width: 6),
        Text(label, style: AppTheme.body(size: 13.5, weight: FontWeight.w800)),
      ],
    );
  }
}

class _LabeledField extends StatelessWidget {
  final String label;
  final Widget child;

  const _LabeledField({required this.label, required this.child});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label.toUpperCase(),
          style: AppTheme.body(
            size: 11.5,
            weight: FontWeight.w800,
            color: AppColors.navySoft,
          ),
        ),
        const SizedBox(height: 6),
        child,
      ],
    );
  }
}
