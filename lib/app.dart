import 'package:material_ui/material_ui.dart';
import 'package:reelcount/screens/home_shell.dart';
import 'package:reelcount/screens/onboarding_screen.dart';
import 'package:reelcount/services/reelcount_gateway.dart';
import 'package:reelcount/storage/first_run.dart';
import 'package:reelcount/theme/app_theme.dart';

const String _consentText =
    'ReelCount uses Android\u2019s Accessibility Service to detect Reels and '
    'Shorts being viewed. It cannot read passwords, messages, or any content. '
    'All data stays on your device. The only network use is checking GitHub '
    'for app updates and downloading them when you tap Update.';

/// Three-stage gate: loading -> consent -> onboarding -> tabs.
class ReelCountApp extends StatefulWidget {
  const ReelCountApp({super.key, this.gateway, this.firstRunStore});

  /// Defaults to the native gateway in the real app; tests pass a fake.
  final ReelCountGateway? gateway;

  /// Defaults to SharedPreferences; tests pass an in-memory store.
  final FirstRunStore? firstRunStore;

  @override
  State<ReelCountApp> createState() => _ReelCountAppState();
}

class _ReelCountAppState extends State<ReelCountApp> {
  _Stage _stage = _Stage.loading;

  late final ReelCountGateway _gateway =
      widget.gateway ?? NativeReelCountGateway.instance;
  late final FirstRunStore _firstRun =
      widget.firstRunStore ?? PrefsFirstRunStore();

  @override
  void initState() {
    super.initState();
    _boot();
  }

  Future<void> _boot() async {
    var stage = _Stage.consent;
    try {
      if (await _firstRun.hasAcceptedConsent()) {
        stage = await _firstRun.hasFinishedOnboarding()
            ? _Stage.app
            : _Stage.onboarding;
      }
    } on Object {
      // A failed read leaves the user on the consent screen.
    }
    if (!mounted) return;
    setState(() => _stage = stage);
  }

  /// A failed write must not trap the user on either first-run screen.
  Future<void> _advance(Future<void> Function() write, _Stage next) async {
    try {
      await write();
    } on Object {
      // Continue anyway: the next screen is more useful than a stuck button.
    }
    if (!mounted) return;
    setState(() => _stage = next);
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'ReelCount',
      debugShowCheckedModeBanner: false,
      theme: buildTheme(),
      // HomeShell brings its own Scaffold and AppBar, which already avoid the
      // status bar; the first-run screens need a SafeArea of their own.
      home: Scaffold(
        body: switch (_stage) {
          _Stage.loading => const _LoadingView(),
          _Stage.consent => SafeArea(
            child: _ConsentView(
              onAccept: () =>
                  _advance(_firstRun.acceptConsent, _Stage.onboarding),
            ),
          ),
          _Stage.onboarding => SafeArea(
            child: OnboardingScreen(
              gateway: _gateway,
              onContinue: () =>
                  _advance(_firstRun.finishOnboarding, _Stage.app),
            ),
          ),
          _Stage.app => HomeShell(gateway: _gateway),
        },
      ),
    );
  }
}

enum _Stage { loading, consent, onboarding, app }

class _LoadingView extends StatelessWidget {
  const _LoadingView();

  @override
  Widget build(BuildContext context) {
    return const Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          CircularProgressIndicator(color: AppColors.accent),
          SizedBox(height: Spacing.sm),
          Text(
            'Loading ReelCount…',
            style: TextStyle(color: AppColors.muted, fontSize: 14),
          ),
        ],
      ),
    );
  }
}

class _ConsentView extends StatelessWidget {
  const _ConsentView({required this.onAccept});

  final VoidCallback onAccept;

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
            '👋',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 40),
          ),
        ),
        const SizedBox(height: Spacing.sm),
        const Text(
          'Before we start',
          textAlign: TextAlign.center,
          style: TextStyle(
            color: AppColors.text,
            fontSize: 26,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: Spacing.md),
        const Text(
          _consentText,
          textAlign: TextAlign.center,
          style: TextStyle(color: AppColors.text, fontSize: 15, height: 1.5),
        ),
        const SizedBox(height: Spacing.lg),
        const AppCard(
          child: Text(
            '• No ads, no analytics and no trackers.\n'
            '• The network is used only for app updates from GitHub.\n'
            '• Counts are stored in a local database on this phone. '
            'Uninstalling the app deletes them.',
            style: TextStyle(color: AppColors.muted, fontSize: 14, height: 1.6),
          ),
        ),
        const SizedBox(height: Spacing.lg),
        PrimaryButton(label: 'I understand, continue', onPressed: onAccept),
      ],
    );
  }
}
