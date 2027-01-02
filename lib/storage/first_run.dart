import 'package:shared_preferences/shared_preferences.dart';

const String _consentKey = 'reelcount.consent.v1';
const String _consentAtKey = 'reelcount.consent.at';
const String _consentVersionKey = 'reelcount.consent.version';
const String _onboardedKey = 'reelcount.onboarded.v1';
const String _consentVersion = 'v1';

/// First-run flags. An interface so tests use an in-memory store.
abstract interface class FirstRunStore {
  Future<bool> hasAcceptedConsent();
  Future<void> acceptConsent();
  Future<bool> hasFinishedOnboarding();
  Future<void> finishOnboarding();
}

/// Real store, backed by SharedPreferences.
class PrefsFirstRunStore implements FirstRunStore {
  @override
  Future<bool> hasAcceptedConsent() async {
    final prefs = await SharedPreferences.getInstance();
    // The stored version must match the current consent text, so a future
    // text change asks again instead of silently reusing the old accept.
    return prefs.getString(_consentKey) == 'accepted' &&
        prefs.getString(_consentVersionKey) == _consentVersion;
  }

  @override
  Future<void> acceptConsent() async {
    final prefs = await SharedPreferences.getInstance();
    final accepted = await prefs.setString(_consentKey, 'accepted');
    final at = await prefs.setInt(
      _consentAtKey,
      DateTime.now().millisecondsSinceEpoch,
    );
    final version = await prefs.setString(_consentVersionKey, _consentVersion);
    if (!accepted || !at || !version) {
      throw StateError('Could not persist consent');
    }
  }

  @override
  Future<bool> hasFinishedOnboarding() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_onboardedKey) == 'true';
  }

  @override
  Future<void> finishOnboarding() async {
    final prefs = await SharedPreferences.getInstance();
    if (!await prefs.setString(_onboardedKey, 'true')) {
      throw StateError('Could not persist onboarding state');
    }
  }
}
