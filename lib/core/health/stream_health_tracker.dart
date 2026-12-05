import 'package:flutter/foundation.dart';

enum StreamHealthStatus {
  working,
  unknown,
  failed,
}

class StreamFailureRecord {
  const StreamFailureRecord({
    required this.failedAt,
    required this.failCount,
    this.reason,
  });

  final DateTime failedAt;
  final int failCount;
  final String? reason;
}

/// Session-scoped in-memory tracker for stream reliability.
/// Working streams are prioritized ahead of untested streams, and known-failed
/// streams are pushed to the back of fallback order.
class StreamHealthTracker extends ChangeNotifier {
  final Set<String> _workingUrls = <String>{};
  final Map<String, StreamFailureRecord> _failedUrls =
      <String, StreamFailureRecord>{};

  void markWorking(String url) {
    final removedFailure = _failedUrls.remove(url) != null;
    final addedWorking = _workingUrls.add(url);
    if (removedFailure || addedWorking) {
      notifyListeners();
    }
  }

  void markFailed(String url, {String? reason}) {
    _workingUrls.remove(url);
    final existing = _failedUrls[url];
    _failedUrls[url] = StreamFailureRecord(
      failedAt: DateTime.now(),
      failCount: (existing?.failCount ?? 0) + 1,
      reason: reason ?? existing?.reason,
    );
    notifyListeners();
  }

  StreamHealthStatus statusOf(String url) {
    if (_workingUrls.contains(url)) return StreamHealthStatus.working;
    if (_failedUrls.containsKey(url)) return StreamHealthStatus.failed;
    return StreamHealthStatus.unknown;
  }

  String? failureReasonOf(String url) => _failedUrls[url]?.reason;

  int failCountOf(String url) => _failedUrls[url]?.failCount ?? 0;

  /// Returns a new list ordered so working streams come first, untested streams
  /// second, and failed streams last (ordered by fewest failures).
  List<T> prioritize<T>(List<T> streams, String Function(T) urlOf) {
    if (streams.length <= 1) return List<T>.of(streams);

    final indexed = streams.indexed.toList(growable: false);
    indexed.sort((a, b) {
      final urlA = urlOf(a.$2);
      final urlB = urlOf(b.$2);
      final rankA = _rank(urlA);
      final rankB = _rank(urlB);
      if (rankA != rankB) return rankA.compareTo(rankB);

      if (rankA == 2) {
        final failsA = failCountOf(urlA);
        final failsB = failCountOf(urlB);
        if (failsA != failsB) return failsA.compareTo(failsB);
      }
      return a.$1.compareTo(b.$1);
    });

    return indexed.map((entry) => entry.$2).toList(growable: false);
  }

  int _rank(String url) {
    return switch (statusOf(url)) {
      StreamHealthStatus.working => 0,
      StreamHealthStatus.unknown => 1,
      StreamHealthStatus.failed => 2,
    };
  }

  void clear() {
    if (_workingUrls.isEmpty && _failedUrls.isEmpty) return;
    _workingUrls.clear();
    _failedUrls.clear();
    notifyListeners();
  }
}
