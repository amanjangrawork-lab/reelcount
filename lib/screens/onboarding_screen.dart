import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:reelcount/services/reelcount_gateway.dart';
import 'package:reelcount/theme/app_theme.dart';
import 'package:reelcount/widgets/permission_card.dart';

/// First-run permission setup. `Continue` needs the accessibility service.
class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({
    super.key,
    required this.gateway,
    required this.onContinue,
  });

  final ReelCountGateway gateway;
  final VoidCallback onContinue;

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen>
    with WidgetsBindingObserver {
  bool _accessibilityOn = false;
  bool _overlayOn = false;
  bool _notificationsOn = false;
  bool _askedForNotifications = false;
  String? _error;

  /// Discards results from refreshes a newer refresh has already overtaken.
  int _refreshGen = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    // Read the real permission state first, then ask once if still off.
    // Asking blind re-prompted users who had already granted, and a slow
    // first refresh could overwrite a fresh grant with a stale `false`.
    _refresh().then((_) => _askForNotifications());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _refresh();
  }

  Future<void> _refresh() async {
    final gen = ++_refreshGen;
    try {
      final (accessibility, overlay, notifications) = await (
        widget.gateway.isAccessibilityServiceEnabled(),
        widget.gateway.isOverlayPermissionGranted(),
        widget.gateway.areNotificationsEnabled(),
      ).wait;

      if (!mounted || gen != _refreshGen) return;
      setState(() {
        _accessibilityOn = accessibility;
        _overlayOn = overlay;
        _notificationsOn = notifications;
        _error = null;
      });
    } on Object {
      // Covers ParallelWaitError and other Error subtypes from `.wait`.
      if (!mounted || gen != _refreshGen) return;
      setState(() => _error = 'Could not read permission state.');
    }
  }

  /// Opens the Android 13+ dialog once, then shows the answer on the card.
  Future<void> _askForNotifications() async {
    if (_askedForNotifications || _notificationsOn) return;
    _askedForNotifications = true;
    await _requestNotifications();
  }

  Future<void> _requestNotifications() async {
    try {
      final granted = await widget.gateway.requestNotificationPermission();
      if (!mounted) return;
      setState(() => _notificationsOn = granted);
    } on Object {
      if (!mounted) return;
      setState(() => _error = 'Could not ask for notification permission.');
    }
  }

  Future<void> _open(Future<void> Function() action) async {
    try {
      await action();
    } on Object {
      if (!mounted) return;
      setState(() => _error = 'Could not open settings.');
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(
        Spacing.lg,
        Spacing.lg,
        Spacing.lg,
        Spacing.xl,
      ),
      children: [
        const ExcludeSemantics(
          child: Text(
            '📵',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 44),
          ),
        ),
        const SizedBox(height: Spacing.sm),
        const Text(
          "Let's set up ReelCount",
          textAlign: TextAlign.center,
          style: TextStyle(
            color: AppColors.text,
            fontSize: 26,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: Spacing.sm),
        const Text(
          'ReelCount needs one special permission to notice when a Reel or Short '
          'is on screen. It never reads text, messages, photos or passwords — it '
          'only checks which app is in front and whether a known video container '
          'is visible.',
          textAlign: TextAlign.center,
          style: TextStyle(color: AppColors.muted, fontSize: 15, height: 1.45),
        ),
        const SizedBox(height: Spacing.lg),
        PermissionCard(
          title: '1. Accessibility Service',
          description:
              "Android's Accessibility Service is how an app can tell which "
              'screen is showing. ReelCount uses it to recognise Reels and '
              'Shorts and to press Back when your limit is reached. Find '
              '“ReelCount” in the list and switch it on.',
          granted: _accessibilityOn,
          actionLabel: 'Enable Accessibility Service',
          onPressed: () => _open(widget.gateway.openAccessibilitySettings),
        ),
        PermissionCard(
          title: '2. Notifications',
          description:
              'The ongoing “Today: N reels” notification shows the live count '
              'and has a Stop action. Android 13 and newer ask you to allow '
              'notifications for it.',
          granted: _notificationsOn,
          actionLabel: 'Allow notifications',
          onPressed: _requestNotifications,
        ),
        PermissionCard(
          title: '3. Draw over other apps',
          description:
              'Optional. This lets the little counter pill float on top of '
              'Instagram, YouTube, Facebook and Snapchat, and shows the '
              'full-screen reminder when you hit your limit.',
          granted: _overlayOn,
          actionLabel: 'Allow Overlay',
          onPressed: () => _open(widget.gateway.requestOverlayPermission),
        ),
        Container(
          margin: const EdgeInsets.only(top: Spacing.sm),
          padding: const EdgeInsets.all(Spacing.md),
          decoration: BoxDecoration(
            color: AppColors.successBackground,
            borderRadius: BorderRadius.circular(Radii.button),
          ),
          child: const Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Private by design',
                style: TextStyle(
                  color: AppColors.successText,
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                ),
              ),
              SizedBox(height: Spacing.xs),
              Text(
                'Counts live only in a database on this phone. ReelCount uses '
                'the network only to download app updates from GitHub.',
                style: TextStyle(
                  color: AppColors.successText,
                  fontSize: 13,
                  height: 1.45,
                ),
              ),
            ],
          ),
        ),
        if (_error != null)
          Padding(
            padding: const EdgeInsets.only(top: Spacing.md),
            child: Text(
              _error!,
              textAlign: TextAlign.center,
              style: const TextStyle(color: AppColors.danger, fontSize: 13),
            ),
          ),
        const SizedBox(height: Spacing.lg),
        PrimaryButton(
          label: 'Continue',
          onPressed: _accessibilityOn ? widget.onContinue : null,
        ),
        if (!_accessibilityOn)
          const Padding(
            padding: EdgeInsets.only(top: Spacing.md),
            child: Text(
              'Turn on the Accessibility Service to continue. Come back to this '
              'screen and the checkmark will appear automatically.',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: AppColors.muted,
                fontSize: 12,
                height: 1.5,
              ),
            ),
          ),
      ],
    );
  }
}
