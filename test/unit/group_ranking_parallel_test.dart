import 'package:desky/core/api/api_client.dart';
import 'package:desky/data/repositories/group_repository.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

/// The group member and ranking endpoints each had a fallback that ran *after*
/// the first attempt returned nothing. Two sequential waits are what left the
/// group tab on a spinner for ~10-15 seconds when the first host was slow, so
/// both candidates are now raced and the first non-empty answer wins.
class _RacingApiClient extends ApiClient {
  _RacingApiClient({required this.responder}) : super(customDio: Dio());

  final Object? Function(String path) responder;
  final List<String> requested = [];
  int _inFlight = 0;
  int maxInFlight = 0;

  @override
  Future<Response<dynamic>> get(
    String path, {
    Map<String, dynamic>? queryParameters,
    Options? options,
    String? baseUrl,
  }) async {
    requested.add(path);
    _inFlight++;
    if (_inFlight > maxInFlight) maxInFlight = _inFlight;
    await Future<void>.delayed(const Duration(milliseconds: 30));
    _inFlight--;
    return Response<dynamic>(
      requestOptions: RequestOptions(path: path),
      data: responder(path),
      statusCode: 200,
    );
  }
}

Map<String, Object?> _member(String name, int sm) => <String, Object?>{
      'ud': name.hashCode.abs() % 1000 + 1,
      'n': name,
      'dl': <String, Object?>{'sm': sm, 'is': false},
    };

void main() {
  test('fetchGroupRanks asks both hosts at the same time', () async {
    final api = _RacingApiClient(
      responder: (_) => <String, Object?>{'s': false, 'c': '108'},
    );

    await GroupRepository(apiClient: api).fetchGroupRanks(7);

    expect(api.requested, hasLength(2));
    expect(
      api.maxInFlight,
      2,
      reason: 'the fallback must not wait for the first attempt to finish',
    );
  });

  test('fetchGroupRanks returns the host that has data', () async {
    final api = _RacingApiClient(responder: (path) {
      if (path.contains('picf.tgclab.com')) {
        return <String, Object?>{
          's': true,
          'ms': <Object?>[_member('Colega', 5000)],
        };
      }
      return <String, Object?>{'s': true, 'ms': <Object?>[]};
    });

    final ranks = await GroupRepository(apiClient: api).fetchGroupRanks(7);

    expect(ranks.map((m) => m.name), <String>['Colega']);
    expect(ranks.first.studyMs, 5000);
  });

  test('fetchGroupRanks sorts by study time descending', () async {
    final api = _RacingApiClient(
      responder: (_) => <String, Object?>{
        's': true,
        'ms': <Object?>[_member('Menor', 1000), _member('Maior', 9000)],
      },
    );

    final ranks = await GroupRepository(apiClient: api).fetchGroupRanks(7);

    expect(ranks.map((m) => m.name), <String>['Maior', 'Menor']);
  });

  test('fetchMembers also races both request shapes', () async {
    final api = _RacingApiClient(
      responder: (_) => <String, Object?>{
        's': true,
        'ms': <Object?>[_member('Membro', 2000)],
      },
    );

    final members = await GroupRepository(apiClient: api).fetchMembers(7);

    expect(members.map((m) => m.name), <String>['Membro']);
    expect(api.maxInFlight, 2);
  });

  test('a failing candidate does not lose the healthy one', () async {
    // The two ranking candidates live on different hosts, so one being down
    // must not take the other with it.
    final api = _RacingApiClient(responder: (path) {
      if (path.startsWith('/logs/')) throw StateError('host down');
      return <String, Object?>{
        's': true,
        'ms': <Object?>[_member('Sobrevivente', 700)],
      };
    });

    final ranks = await GroupRepository(apiClient: api).fetchGroupRanks(7);

    expect(ranks.map((m) => m.name), <String>['Sobrevivente']);
  });

  test('both hosts empty yields an empty list, not an error', () async {
    final api = _RacingApiClient(
      responder: (_) => <String, Object?>{'s': true, 'ms': <Object?>[]},
    );

    final ranks = await GroupRepository(apiClient: api).fetchGroupRanks(7);

    expect(ranks, isEmpty);
  });
}
