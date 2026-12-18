import 'package:desky/data/models/offline_session_model.dart';
import 'package:desky/data/repositories/offline_sync_repository.dart';
import 'package:desky/data/repositories/timer_repository.dart';
import 'package:desky/features/timer/offline_sync_notifier.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The offline queue used to sit until the user pressed the manual sync chip:
/// nothing drained it in the background. These tests pin the auto-drain so a
/// failed stop reaches the server without user action.
class _CountingRepository extends OfflineSyncRepository {
  _CountingRepository() : super(timerRepository: TimerRepository());

  List<OfflineSessionModel> pending = [
    OfflineSessionModel(
      id: 'session-1',
      subjectId: 9,
      subjectTitle: 'Física',
      startAt: DateTime(2026, 12, 15, 10),
      stopAt: DateTime(2026, 12, 15, 12),
      studyMs: 7200000,
      createdAt: DateTime(2026, 12, 15, 12),
    ),
  ];
  int syncCalls = 0;
  int syncFailures = 0;
  bool failSync = false;

  @override
  Future<List<OfflineSessionModel>> getPendingSessions() async => pending;

  @override
  Future<SyncResult> syncAllPending() async {
    syncCalls++;
    if (failSync) {
      syncFailures++;
      // A failed sync keeps the slice queued for the next attempt.
      return SyncResult(
          totalSynced: 0,
          totalFailed: pending.length,
          remaining: pending.length);
    }
    pending = const [];
    return SyncResult(totalSynced: 1, totalFailed: 0, remaining: 0);
  }
}

OfflineSessionModel _session(String id) => OfflineSessionModel(
      id: id,
      subjectId: 9,
      subjectTitle: 'Física',
      startAt: DateTime(2026, 12, 15, 10),
      stopAt: DateTime(2026, 12, 15, 12),
      studyMs: 7200000,
      createdAt: DateTime(2026, 12, 15, 12),
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('the queue is drained automatically within the interval', () async {
    SharedPreferences.setMockInitialValues({});
    final repo = _CountingRepository();
    final notifier = OfflineSyncNotifier(
      repository: repo,
      autoDrainInterval: const Duration(milliseconds: 60),
    );
    addTearDown(notifier.dispose);

    expect(repo.syncCalls, 0,
        reason: 'nothing was drained before the interval');
    await Future<void>.delayed(const Duration(milliseconds: 220));

    expect(repo.syncCalls, greaterThanOrEqualTo(1));
    expect(notifier.state.hasPending, isFalse,
        reason: 'a drained queue must not keep the pending chip');
  });

  test('a drained queue stays drained (no repeated syncs of the same slice)',
      () async {
    SharedPreferences.setMockInitialValues({});
    final repo = _CountingRepository();
    final notifier = OfflineSyncNotifier(
      repository: repo,
      autoDrainInterval: const Duration(milliseconds: 60),
    );
    addTearDown(notifier.dispose);

    await Future<void>.delayed(const Duration(milliseconds: 250));
    final callsAfterFirstDrain = repo.syncCalls;
    expect(callsAfterFirstDrain, greaterThanOrEqualTo(1));

    await Future<void>.delayed(const Duration(milliseconds: 150));
    // The successful sync emptied the queue: later ticks must be no-ops.
    expect(repo.syncCalls, callsAfterFirstDrain);
    expect(notifier.state.pendingSessions, isEmpty);
  });

  test('a failed sync keeps the slice and a later tick retries it', () async {
    SharedPreferences.setMockInitialValues({});
    final repo = _CountingRepository()..failSync = true;
    final notifier = OfflineSyncNotifier(
      repository: repo,
      autoDrainInterval: const Duration(milliseconds: 60),
    );
    addTearDown(notifier.dispose);

    await Future<void>.delayed(const Duration(milliseconds: 250));
    final callsDuringFailure = repo.syncCalls;
    expect(callsDuringFailure, greaterThanOrEqualTo(1));
    expect(notifier.state.hasPending, isTrue,
        reason: 'the server refused, so the slice stays queued');

    // The network comes back: the very next tick drains it.
    repo.failSync = false;
    await Future<void>.delayed(const Duration(milliseconds: 150));
    expect(repo.syncCalls, greaterThan(callsDuringFailure));
    expect(notifier.state.hasPending, isFalse);
  });

  test('slices enqueued straight into the repository are picked up', () async {
    SharedPreferences.setMockInitialValues({});
    final repo = _CountingRepository()..pending = const [];
    final notifier = OfflineSyncNotifier(
      repository: repo,
      autoDrainInterval: const Duration(milliseconds: 80),
    );
    addTearDown(notifier.dispose);

    // The timer notifier enqueues through the repository, not this notifier,
    // so the drain must re-read the queue instead of trusting its own state.
    repo.pending = [_session('late-session')];

    await Future<void>.delayed(const Duration(milliseconds: 250));
    expect(repo.syncCalls, greaterThanOrEqualTo(1));
    expect(notifier.state.hasPending, isFalse);
  });

  test('an empty queue never triggers sync attempts', () async {
    SharedPreferences.setMockInitialValues({});
    final repo = _CountingRepository()..pending = const [];
    final notifier = OfflineSyncNotifier(
      repository: repo,
      autoDrainInterval: const Duration(milliseconds: 60),
    );
    addTearDown(notifier.dispose);

    await Future<void>.delayed(const Duration(milliseconds: 220));
    expect(repo.syncCalls, 0,
        reason: 'syncing an empty queue is a pointless request');
    expect(notifier.state.hasPending, isFalse);
  });
}
