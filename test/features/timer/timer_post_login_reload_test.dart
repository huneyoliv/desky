import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:desky/data/models/subject_model.dart';
import 'package:desky/data/repositories/subject_repository.dart';
import 'package:desky/data/repositories/timer_repository.dart';
import 'package:desky/features/timer/timer_notifier.dart';

class _FakeTimerRepository extends TimerRepository {
  int dailyLogCalls = 0;

  @override
  Future<Map<String, dynamic>?> fetchDailyLog(
    DateTime date, {
    Duration? gmtOffset,
    int resetHour = 5,
  }) async {
    dailyLogCalls++;
    return {'s': true, 'dl': {'is': false}};
  }
}

/// Counts `fetchSubjectsData` calls and can start returning subjects only
/// after the login happened, reproducing the "subjects appear only after
/// restarting the app" report: the notifier is constructed pre-auth, the
/// first load runs without a token and only the post-login reload may
/// succeed.
class _AuthGatedSubjectRepository extends SubjectRepository {
  int fetchCalls = 0;
  bool authenticated = false;

  @override
  Future<SubjectFetchResult> fetchSubjectsData({
    String language = 'pt',
    String timezone = 'UTC',
    int version = 1,
  }) async {
    fetchCalls++;
    if (!authenticated) {
      return const SubjectFetchResult(subjects: [], todayTotalMs: 0);
    }
    return const SubjectFetchResult(
      subjects: [SubjectModel(id: 7, title: 'Fizica', colorInt: 4292557552)],
      todayTotalMs: 1000,
    );
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('post-login subject reload (subjects only appeared after an app restart)', () {
    late _FakeTimerRepository timerRepository;
    late _AuthGatedSubjectRepository subjectRepository;

    setUp(() {
      SharedPreferences.setMockInitialValues({});
      timerRepository = _FakeTimerRepository();
      subjectRepository = _AuthGatedSubjectRepository();
    });

    test('onAuthenticated reloads subjects after the login completes', () async {
      final notifier = TimerNotifier(
        timerRepository: timerRepository,
        subjectRepository: subjectRepository,
      );
      addTearDown(notifier.dispose);
      await notifier.ready;
      // The pre-auth constructor load: empty, and no retry was queued.
      expect(subjectRepository.fetchCalls, greaterThanOrEqualTo(1));
      expect(notifier.state.subjects, isEmpty);

      // The login finished; the provider wiring calls onAuthenticated.
      subjectRepository.authenticated = true;
      await notifier.onAuthenticated();

      expect(notifier.state.subjects.map((s) => s.id), contains(7));
    });
  });
}
