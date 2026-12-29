import 'package:flutter_test/flutter_test.dart';
import 'package:reelcount/theme/app_theme.dart';

void main() {
  group('brainState', () {
    test('uses the four brackets from the spec', () {
      expect(brainState(0).label, 'Calm');
      expect(brainState(50).label, 'Calm');
      expect(brainState(51).label, 'Warming up');
      expect(brainState(100).label, 'Warming up');
      expect(brainState(101).label, 'Heavy');
      expect(brainState(200).label, 'Heavy');
      expect(brainState(201).label, 'Scroll overload');
    });
  });

  group('clampLimit', () {
    test('stays inside 10..500', () {
      expect(clampLimit(0), 10);
      expect(clampLimit(-50), 10);
      expect(clampLimit(9999), 500);
      expect(clampLimit(120), 120);
    });
  });
}
