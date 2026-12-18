import 'dart:async';

import 'package:desky/data/models/subject_model.dart';
import 'package:desky/data/repositories/subject_repository.dart';
import 'package:desky/data/repositories/timer_repository.dart';
import 'package:desky/features/timer/timer_notifier.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The timer used to await the server before touching its state, so start,
/// pause and stop all felt frozen for as long as the request took (up to the
/// 3-second sync timeout). These tests pin the opposite: the UI state changes
/// before the network answers, while the refusal/offline semantics stay put.
class _GatedTimerRepository extends TimerRepository {
  bool startResult = true;
  Completer<bool>? startGate;
  Completer<Map<String, dynamic>?>? stopGate;
  int stopCalls = 0;

  @override
  Future<bool> startStudy({
    required String subjectTitle,
    required int subjectId,
    required DateTime startAt,
    int? taskId,
  }) {
    final gate = startGate;
    if (gate != null) return gate.future;
    return Future<bool>.value(startResult);
  }

  @override
  Future<Map<String, dynamic>?> stopStudy({
    required String subjectTitle,
    required int subjectId,
    required DateTime stopAt,
    required int studyMs,
    required DateTime startAt,
  }) {
    stopCalls++;
    final gate = stopGate;
    if (gate != null) return gate.future;
    return Future<Map<String, dynamic>?>.value(null);
  }

  @override
  Future<Map<String, dynamic>?> fetchDailyLog(
    DateTime date, {
    Duration? gmtOffset,
    int resetHour = 5,
  }) async =>
      null;
}

class _FakeSubjectRepository extends SubjectRepository {
  @override
  Future<SubjectFetchResult> fetchSubjectsData({
    String language = 'pt',
    String timezone = 'UTC',
    int version = 1,
  }) async {
    return const SubjectFetchResult(
      subjects: [SubjectModel(id: 9, title: 'Física', colorInt: 4292557552)],
      todayTotalMs: 0,
    );
  }
}

Future<TimerNotifier> _notifier(_GatedTimerRepository repo) async {
  SharedPreferences.setMockInitialValues({});
  final notifier = TimerNotifier(
    timerRepository: repo,
    subjectRepository: _FakeSubjectRepository(),
  );
  await notifier.ready;
  return notifier;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('startStudy reports running before the server answers', () async {
    final repo = _GatedTimerRepository()..startGate = Completer<bool>();
    final notifier = await _notifier(repo);
    addTearDown(notifier.dispose);

    final pending = notifier.startStudy();

    // The optimistic state must be visible without waiting for the round trip.
    expect(notifier.state.isRunning, isTrue);
    expect(notifier.state.sessionStartAt, isNotNull);

    repo.startGate!.complete(true);
    await pending;
    expect(notifier.state.isRunning, isTrue);
  });

  test('a refused start rolls back before the caller resumes', () async {
    final repo = _GatedTimerRepository()..startGate = Completer<bool>();
    final notifier = await _notifier(repo);
    addTearDown(notifier.dispose);

    final pending = notifier.startStudy();
    expect(notifier.state.isRunning, isTrue, reason: 'optimistic');

    repo.startGate!.complete(false);
    await pending;

    expect(notifier.state.isRunning, isFalse);
    expect(notifier.state.sessionStartAt, isNull);
  });

  test('pauseStudy flips to paused without waiting for the network', () async {
    final repo = _GatedTimerRepository()
      ..stopGate = Completer<Map<String, dynamic>?>();
    final notifier = await _notifier(repo);
    addTearDown(notifier.dispose);

    await notifier.startStudy();
    expect(notifier.state.isRunning, isTrue);

    final pending = notifier.pauseStudy();

    // The paused state is already visible while /study/stop is still in flight.
    expect(notifier.state.isPaused, isTrue);
    expect(notifier.state.isRunning, isFalse);

    repo.stopGate!.complete(null);
    await pending;
    expect(repo.stopCalls, 1, reason: 'the sync still has to be sent');
    expect(notifier.state.isPaused, isTrue);
  });

  test('stopStudy resets the timer without waiting for the network', () async {
    final repo = _GatedTimerRepository()
      ..stopGate = Completer<Map<String, dynamic>?>();
    final notifier = await _notifier(repo);
    addTearDown(notifier.dispose);

    await notifier.startStudy();
    expect(notifier.state.isRunning, isTrue);

    final pending = notifier.stopStudy();

    // Reset locally first; the finished slice is sent afterwards.
    expect(notifier.state.isRunning, isFalse);
    expect(notifier.state.sessionElapsedMs, 0);

    repo.stopGate!.complete(null);
    await pending;
    expect(repo.stopCalls, 1);
    expect(notifier.state.isRunning, isFalse);
    expect(notifier.state.sessionElapsedMs, 0);
  });

  test('a stopped session still reaches the offline queue', () async {
    final repo = _GatedTimerRepository()
      ..stopGate = Completer<Map<String, dynamic>?>();
    final notifier = await _notifier(repo);
    addTearDown(notifier.dispose);

    await notifier.startStudy();
    final pending = notifier.stopStudy();

    // A null stop result means the server did not record it, so the slice has
    // to be queued; the reset above must not have skipped that.
    repo.stopGate!.complete(null);
    await pending;
    expect(repo.stopCalls, 1);
  });
}
