import 'package:desky/core/api/api_client.dart';
import 'package:desky/data/repositories/notification_repository.dart';
import 'package:desky/features/notifications/widgets/notification_panel_dialog.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeApiClient extends ApiClient {
  _FakeApiClient() : super(customDio: Dio());

  final List<String> postPaths = [];

  @override
  Future<Response<dynamic>> get(
    String path, {
    Map<String, dynamic>? queryParameters,
    Options? options,
    String? baseUrl,
  }) async {
    return Response<dynamic>(
      requestOptions: RequestOptions(path: path),
      statusCode: 200,
      data: {
        's': true,
        'ns': [for (final id in [1, 2, 3]) _notice(id)],
      },
    );
  }

  @override
  Future<Response<dynamic>> post(
    String path, {
    dynamic data,
    Options? options,
    String? baseUrl,
  }) async {
    postPaths.add(path);
    return Response<dynamic>(
      requestOptions: RequestOptions(path: path),
      statusCode: 200,
      data: {'s': true},
    );
  }
}

Map<String, dynamic> _notice(int id) => {
      'id': id,
      'i1': 'Notice $id',
      'i2': '',
      'i3': '',
      'i4': '',
      'ir': id == 3,
      'nt': 'GROUP_WARNING',
      'c': '2026-11-13 07:33:00.000000',
    };

NotificationRepository _repo(ApiClient api, SharedPreferences prefs) =>
    NotificationRepository(apiClient: api, prefs: prefs);

Widget _panel(NotificationRepository repository) => ProviderScope(
      overrides: [notificationRepositoryProvider.overrideWithValue(repository)],
      child: const MaterialApp(home: NotificationPanelDialog()),
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets('clear all persists every displayed ID and hides on next fetch', (
    tester,
  ) async {
    final prefs = await SharedPreferences.getInstance();
    final api = _FakeApiClient();
    final repository = _repo(api, prefs);
    await tester.pumpWidget(_panel(repository));
    await tester.pumpAndSettle();

    expect(find.text('Notice 1'), findsOneWidget);
    await tester.tap(find.byIcon(Icons.delete_sweep_outlined));
    await tester.pumpAndSettle();

    expect(await repository.getDeletedIds(), {1, 2, 3});
    final freshRepository = _repo(_FakeApiClient(), prefs);
    expect(await freshRepository.fetchNotifications(), isEmpty);
    expect(await freshRepository.fetchUnreadCount(), 0);
  });

  testWidgets('single delete persists across repository instances and unread count', (
    tester,
  ) async {
    final prefs = await SharedPreferences.getInstance();
    final api = _FakeApiClient();
    final repository = _repo(api, prefs);
    await tester.pumpWidget(_panel(repository));
    await tester.pumpAndSettle();

    await tester.tap(find.byIcon(Icons.delete_outline).first);
    await tester.pumpAndSettle();

    expect(await repository.getDeletedIds(), {1});
    final freshRepository = _repo(_FakeApiClient(), prefs);
    final visible = await freshRepository.fetchNotifications();
    expect(visible.map((n) => n.id), {2, 3});
    expect(await freshRepository.fetchUnreadCount(), 1);
    expect(api.postPaths, everyElement('/user/read-notice'));
    expect(api.postPaths, isNot(contains('/user/notifications/delete')));
  });
}