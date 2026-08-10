import 'package:geolocator/geolocator.dart';

/// A confirmed visit the user has now left.
class ConfirmedExit {
  final double lat;
  final double lng;
  final DateTime enteredAt;
  final DateTime leftAt;

  const ConfirmedExit({
    required this.lat,
    required this.lng,
    required this.enteredAt,
    required this.leftAt,
  });

  int get visitMinutes => leftAt.difference(enteredAt).inMinutes;
}

/// The decision logic behind "has the user actually stopped somewhere, and
/// have they now actually left it".
///
/// Deliberately free of plugins, streams, timers and platform channels:
/// every input is passed in explicitly (including the current time) so the
/// whole state machine can be driven directly in tests. GeofenceManager
/// owns the plumbing; this owns the judgement calls.
///
/// The tolerances here exist because raw GPS is far messier than the
/// simple "am I within X metres" model suggests - a phone sitting still on
/// a cafe table routinely produces fixes scattered over a hundred metres,
/// especially indoors. Treating each reading as literal truth means a
/// stationary user is repeatedly judged to have moved, their dwell timer
/// restarts forever, and no visit is ever confirmed.
class StopDetector {
  StopDetector({
    required this.dwellThreshold,
    this.dwellRadiusMeters = 60.0,
    this.exitRadiusMeters = 100.0,
    this.maxUsableAccuracyMeters = 100.0,
    this.strikesToAbandonStop = 3,
    this.strikesToConfirmExit = 2,
  });

  /// How long the user must stay put before it counts as a real visit
  /// rather than a pause at a crossing. Mutable so a settings change takes
  /// effect without restarting tracking.
  Duration dwellThreshold;

  final double dwellRadiusMeters;
  final double exitRadiusMeters;

  /// Readings vaguer than this can't be reasoned about at the scale this
  /// works at, so they're ignored rather than allowed to move the state
  /// machine on bad data.
  final double maxUsableAccuracyMeters;

  /// Consecutive out-of-range readings needed before a candidate stop is
  /// given up on. One stray fix is normal; three in a row is movement.
  final int strikesToAbandonStop;

  /// Consecutive beyond-the-exit-radius readings needed before declaring
  /// the user has left, so one jittery fix can't fire a spend prompt.
  final int strikesToConfirmExit;

  _PendingStop? _candidate;
  _ActiveVisit? _activeVisit;
  int _awayStrikes = 0;
  int _exitStrikes = 0;

  /// True once a stop has been confirmed and the detector is watching for
  /// the user to leave it.
  bool get hasActiveVisit => _activeVisit != null;

  void reset() {
    _candidate = null;
    _activeVisit = null;
    _awayStrikes = 0;
    _exitStrikes = 0;
  }

  /// Feeds one position in. Returns a [ConfirmedExit] on the reading that
  /// confirms the user has left a visit, and null on every other reading.
  ConfirmedExit? onPosition({
    required double lat,
    required double lng,
    required double accuracy,
    required DateTime now,
  }) {
    if (accuracy > maxUsableAccuracyMeters) return null;

    final visit = _activeVisit;
    if (visit != null) return _checkForExit(visit, lat, lng, accuracy, now);

    _trackCandidateStop(lat, lng, accuracy, now);
    return null;
  }

  void _trackCandidateStop(
    double lat,
    double lng,
    double accuracy,
    DateTime now,
  ) {
    final candidate = _candidate;
    if (candidate == null) {
      _candidate = _PendingStop(lat, lng, now);
      _awayStrikes = 0;
      return;
    }

    final distance = Geolocator.distanceBetween(
      candidate.lat,
      candidate.lng,
      lat,
      lng,
    );

    // Allow for the reading's own error margin: a fix only accurate to
    // +/-40m can legitimately land 40m off the anchor while the phone has
    // not moved at all.
    if (distance > dwellRadiusMeters + accuracy) {
      _awayStrikes++;
      if (_awayStrikes >= strikesToAbandonStop) {
        _candidate = _PendingStop(lat, lng, now);
        _awayStrikes = 0;
      }
      return;
    }

    _awayStrikes = 0;

    if (now.difference(candidate.since) < dwellThreshold) return;

    _activeVisit = _ActiveVisit(candidate.lat, candidate.lng, candidate.since);
    _candidate = null;
    _exitStrikes = 0;
  }

  ConfirmedExit? _checkForExit(
    _ActiveVisit visit,
    double lat,
    double lng,
    double accuracy,
    DateTime now,
  ) {
    final distance = Geolocator.distanceBetween(
      visit.lat,
      visit.lng,
      lat,
      lng,
    );

    if (distance <= exitRadiusMeters + accuracy) {
      _exitStrikes = 0;
      return null;
    }

    _exitStrikes++;
    if (_exitStrikes < strikesToConfirmExit) return null;

    _activeVisit = null;
    _exitStrikes = 0;
    // Deliberately does not seed a new candidate from this position: the
    // user is mid-journey here, and the next reading starts a fresh
    // candidate anyway.
    return ConfirmedExit(
      lat: visit.lat,
      lng: visit.lng,
      enteredAt: visit.enteredAt,
      leftAt: now,
    );
  }
}

class _PendingStop {
  final double lat;
  final double lng;
  final DateTime since;

  _PendingStop(this.lat, this.lng, this.since);
}

class _ActiveVisit {
  final double lat;
  final double lng;
  final DateTime enteredAt;

  _ActiveVisit(this.lat, this.lng, this.enteredAt);
}
