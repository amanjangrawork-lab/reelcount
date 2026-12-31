import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reelcount/models/models.dart';
import 'package:reelcount/services/reelcount_gateway.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const channel = MethodChannel('com.reelcount/native');
  final calls = <MethodCall>[];

  void answer(Object? Function(MethodCall call) handler) {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          calls.add(call);
          return handler(call);
        });
  }

  tearDown(() {
    calls.clear();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });

  test('getTodayCount reads the int and falls back to zero', () async {
    answer((call) => 42);
    final gateway = NativeReelCountGateway();
    expect(await gateway.getTodayCount(), 42);

    answer((call) => null);
    expect(await NativeReelCountGateway().getTodayCount(), 0);
  });

  test('getSettings parses the native map', () async {
    answer(
      (call) => {
        'limit': 120,
        'blockEnabled': true,
        'overlayEnabled': false,
        'allDayLockUntil': 0,
        'lockedNow': false,
        'perAppEnabled': {'com.instagram.android': false},
      },
    );
    final settings = await NativeReelCountGateway().getSettings();

    expect(settings.limit, 120);
    expect(settings.blockEnabled, isTrue);
    expect(settings.isAppEnabled('com.instagram.android'), isFalse);
    expect(settings.isAppEnabled('com.google.android.youtube'), isTrue);
  });

  test('getSettings falls back to defaults for an empty answer', () async {
    answer((call) => null);
    final settings = await NativeReelCountGateway().getSettings();
    expect(settings.limit, ReelCountSettings.defaults.limit);
    expect(settings.overlayEnabled, isTrue);
  });

  test('setLimit sends the limit argument', () async {
    answer((call) => null);
    await NativeReelCountGateway().setLimit(80);

    expect(calls.single.method, 'setLimit');
    expect(calls.single.arguments, {'limit': 80});
  });

  test('getDailyTotals reads a list of maps', () async {
    answer(
      (call) => [
        {'label': '22', 'total': 40},
        {'label': '23', 'total': 55},
      ],
    );
    final days = await NativeReelCountGateway().getDailyTotals(7);

    expect(calls.single.arguments, {'days': 7});
    expect(days.map((day) => day.total), [40, 55]);
  });

  test(
    'getTrackedApps falls back to known names when the call fails',
    () async {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
            throw PlatformException(code: 'boom');
          });
      final apps = await NativeReelCountGateway().getTrackedApps();

      expect(apps, isNotEmpty);
      expect(apps.first.pkg, trackedApps.first.pkg);
      expect(apps.first.name, trackedApps.first.name);
    },
  );
}
