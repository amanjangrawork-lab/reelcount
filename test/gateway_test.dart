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

  test('checkForUpdate parses the release map and falls back to null', () async {
    answer(
      (call) => {
        'version': '0.2.4',
        'apkUrl':
            'https://github.com/amanjangrawork-lab/reelcount/releases/download/'
            'v0.2.4/app-arm64-v8a-release.apk',
        'sizeBytes': 16558134,
      },
    );
    final update = await NativeReelCountGateway().checkForUpdate();
    expect(update?.version, '0.2.4');
    expect(update?.sizeBytes, 16558134);
    expect(update?.apkUrl, contains('app-arm64-v8a-release.apk'));

    answer((call) => null);
    expect(await NativeReelCountGateway().checkForUpdate(), isNull);
  });

  test('downloadUpdate sends the url, version and size', () async {
    answer((call) => null);
    await NativeReelCountGateway().downloadUpdate(
      const AppUpdate(
        version: '0.2.4',
        apkUrl: 'https://github.com/example/app.apk',
        sizeBytes: 10,
      ),
    );

    expect(calls.single.method, 'downloadUpdate');
    expect(calls.single.arguments, {
      'url': 'https://github.com/example/app.apk',
      'version': '0.2.4',
      'sizeBytes': 10,
    });
  });

  test(
    'installUpdate returns the native answer and defaults to false',
    () async {
      answer((call) => true);
      expect(await NativeReelCountGateway().installUpdate(), isTrue);

      answer((call) => null);
      expect(await NativeReelCountGateway().installUpdate(), isFalse);
    },
  );

  test('updateProgress events are parsed from the event map', () {
    final event = eventFromPlatform({
      'event': 'updateProgress',
      'received': 512,
      'total': 2048,
    });
    expect(event, isA<UpdateProgressEvent>());
    event as UpdateProgressEvent;
    expect(event.received, 512);
    expect(event.total, 2048);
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

  test('wrong-typed native replies coerce instead of throwing', () async {
    answer((call) => 'not-a-number');
    final gateway = NativeReelCountGateway();
    expect(await gateway.getTodayCount(), 0);
    expect(await gateway.isAccessibilityServiceEnabled(), isFalse);
    expect(await gateway.installUpdate(), isFalse);
  });

  test(
    'a partial settings map falls back to defaults field by field',
    () async {
      answer((call) => <Object?, Object?>{});
      final settings = await NativeReelCountGateway().getSettings();

      expect(settings.limit, ReelCountSettings.defaults.limit);
      expect(settings.overlayEnabled, isTrue);
    },
  );

  test('a partial update map is not treated as an update', () async {
    answer((call) => <Object?, Object?>{});
    expect(await NativeReelCountGateway().checkForUpdate(), isNull);
  });

  test('getTrackedApps drops entries without a package id', () async {
    answer(
      (call) => [
        {'pkg': 'com.instagram.android', 'name': 'Instagram'},
        {'name': 'No package'},
        {'pkg': null, 'name': 'Null package'},
      ],
    );
    final apps = await NativeReelCountGateway().getTrackedApps();

    expect(apps.map((app) => app.pkg), ['com.instagram.android']);
  });

  test('a failed getTrackedApps lookup is retried, not cached', () async {
    final gateway = NativeReelCountGateway();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          throw PlatformException(code: 'boom');
        });
    expect(await gateway.getTrackedApps(), isNotEmpty);

    answer(
      (call) => [
        {'pkg': 'com.example.only', 'name': 'Only App'},
      ],
    );
    final apps = await gateway.getTrackedApps();
    expect(apps.map((app) => app.pkg), ['com.example.only']);
  });
}
