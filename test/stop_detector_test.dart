import 'package:flutter_test/flutter_test.dart';
import 'package:kharcha2/features/geofence/data/stop_detector.dart';

/// Drives the dwell/exit state machine directly with synthetic GPS
/// readings. This is the logic behind the app's whole premise - "you
/// stopped somewhere, then you left" - and it used to be untestable and
/// wrong: a single stray fix reset the dwell timer, so a user sitting in a
/// cafe with normal urban GPS scatter was never recognised as having
/// stopped at all, and no spend prompt ever fired.
void main() {
  // Kathmandu, near Thamel. Offsets below are converted from metres so the
  // intent of each reading is readable rather than a magic coordinate.
  const baseLat = 27.7172;
  const baseLng = 85.3240;

  /// ~1 degree of latitude is ~111,320m; longitude is scaled by cos(lat),
  /// but staying on one axis keeps the maths obvious.
  double latOffsetForMeters(double meters) => meters / 111320.0;

  late DateTime clock;
  late StopDetector detector;

  setUp(() {
    clock = DateTime(2026, 8, 10, 12, 0, 0);
    detector = StopDetector(dwellThreshold: const Duration(minutes: 5));
  });

  /// Feeds one reading [metersNorth] from the base point.
  ConfirmedExit? feed({
    double metersNorth = 0,
    double accuracy = 10,
    Duration advance = const Duration(seconds: 3),
  }) {
    clock = clock.add(advance);
    return detector.onPosition(
      lat: baseLat + latOffsetForMeters(metersNorth),
      lng: baseLng,
      accuracy: accuracy,
      now: clock,
    );
  }

  /// Sits still at the base point for [minutes], the way a real stationary
  /// phone would keep reporting every few seconds.
  void sitStill(int minutes, {double jitterMeters = 0, double accuracy = 10}) {
    final readings = (minutes * 60) ~/ 3;
    for (var i = 0; i < readings; i++) {
      // Alternate side to side so jitter doesn't accumulate in one
      // direction and quietly become real movement.
      feed(
        metersNorth: i.isEven ? jitterMeters : -jitterMeters,
        accuracy: accuracy,
      );
    }
  }

  group('confirming a stop', () {
    test('does not confirm a visit before the dwell threshold', () {
      sitStill(4);
      expect(detector.hasActiveVisit, isFalse);
    });

    test('confirms a visit once the user has stayed put long enough', () {
      sitStill(6);
      expect(detector.hasActiveVisit, isTrue);
    });

    test('ignores someone merely passing through', () {
      // Walking steadily past: every reading is somewhere new, so no
      // candidate ever survives long enough to become a visit.
      for (var i = 1; i <= 120; i++) {
        feed(metersNorth: i * 30.0);
      }
      expect(detector.hasActiveVisit, isFalse);
    });
  });

  group('tolerating bad GPS', () {
    test('a single wild outlier does not restart the dwell timer', () {
      // This is the regression that broke the feature in the field: four
      // minutes of sitting still, one absurd fix, then one more minute.
      // Total time at the place is over the threshold, so the visit must
      // be confirmed - the outlier should not have reset anything.
      sitStill(4);
      feed(metersNorth: 800); // one stray fix, hundreds of metres off
      sitStill(2);

      expect(
        detector.hasActiveVisit,
        isTrue,
        reason: 'one bad fix must not reset the dwell timer',
      );
    });

    test('tolerates constant jitter within the reading accuracy', () {
      // A phone on a table indoors: every fix lands up to 55m from the
      // last, reported as accurate to +/-40m. That is normal noise, not
      // movement, and must still confirm a visit.
      sitStill(6, jitterMeters: 55, accuracy: 40);
      expect(detector.hasActiveVisit, isTrue);
    });

    test('sustained movement still abandons the stop', () {
      // Three consecutive genuinely-distant readings is real movement,
      // not noise, so the stop is abandoned and re-anchored - meaning the
      // earlier time at the old point no longer counts.
      sitStill(4);
      feed(metersNorth: 500);
      feed(metersNorth: 520);
      feed(metersNorth: 540);
      sitStill(2); // back at base, but the clock restarted at the 540m point

      expect(detector.hasActiveVisit, isFalse);
    });

    test('readings too vague to use are ignored entirely', () {
      // A 300m-accurate fix says almost nothing; acting on it would either
      // fake a departure or destroy a real dwell.
      sitStill(4);
      feed(metersNorth: 5000, accuracy: 300);
      feed(metersNorth: 5000, accuracy: 300);
      feed(metersNorth: 5000, accuracy: 300);
      sitStill(2);

      expect(detector.hasActiveVisit, isTrue);
    });
  });

  group('confirming an exit', () {
    test('fires once the user is consistently away from the stop', () {
      sitStill(6);
      expect(detector.hasActiveVisit, isTrue);

      expect(feed(metersNorth: 300), isNull, reason: 'first fix is debounced');
      final exit = feed(metersNorth: 320);

      expect(exit, isNotNull);
      expect(exit!.lat, closeTo(baseLat, 0.0005));
      expect(detector.hasActiveVisit, isFalse);
    });

    test('does not fire while the user is still inside the exit radius', () {
      sitStill(6);
      for (var i = 0; i < 20; i++) {
        expect(feed(metersNorth: 80), isNull);
      }
      expect(detector.hasActiveVisit, isTrue);
    });

    test('a single jittery fix beyond the radius does not fire a prompt', () {
      sitStill(6);
      expect(feed(metersNorth: 300), isNull);
      // Back inside - that was noise, so the strike count must clear.
      feed(metersNorth: 10);
      expect(feed(metersNorth: 300), isNull);
      expect(detector.hasActiveVisit, isTrue);
    });

    test('reports the place that was left, not where the user ended up', () {
      // The whole point: by the time an exit confirms, the user is
      // hundreds of metres away. Reverse-geocoding the current position
      // would name the wrong place entirely.
      sitStill(6);
      feed(metersNorth: 900);
      final exit = feed(metersNorth: 1200);

      expect(exit, isNotNull);
      expect(
        exit!.lat,
        closeTo(baseLat, 0.0005),
        reason: 'exit must carry the visited place, not the exit point',
      );
      expect(exit.visitMinutes, greaterThanOrEqualTo(5));
    });
  });

  group('multiple stops in one trip', () {
    test('each place visited gets its own exit', () {
      // Cafe.
      sitStill(6);
      feed(metersNorth: 300);
      final firstExit = feed(metersNorth: 350);
      expect(firstExit, isNotNull);

      // Walk to a shop 2km away and settle there.
      for (var i = 1; i <= 10; i++) {
        feed(metersNorth: 350 + i * 150.0);
      }
      for (var i = 0; i < 130; i++) {
        feed(metersNorth: 1850);
      }
      expect(detector.hasActiveVisit, isTrue);

      feed(metersNorth: 2300);
      final secondExit = feed(metersNorth: 2400);

      expect(secondExit, isNotNull);
      expect(
        secondExit!.lat,
        isNot(closeTo(firstExit!.lat, 0.0005)),
        reason: 'the second prompt must be for the second place',
      );
    });
  });

  group('dwell threshold setting', () {
    test('a shorter threshold confirms a visit sooner', () {
      detector.dwellThreshold = const Duration(minutes: 2);
      sitStill(3);
      expect(detector.hasActiveVisit, isTrue);
    });

    test('a longer threshold holds out for longer', () {
      detector.dwellThreshold = const Duration(minutes: 10);
      sitStill(6);
      expect(detector.hasActiveVisit, isFalse);
      sitStill(5);
      expect(detector.hasActiveVisit, isTrue);
    });
  });

  test('reset clears everything', () {
    sitStill(6);
    expect(detector.hasActiveVisit, isTrue);
    detector.reset();
    expect(detector.hasActiveVisit, isFalse);
  });
}
