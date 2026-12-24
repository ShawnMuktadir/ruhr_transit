import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ruhr_transit/core/error/failure.dart';
import 'package:ruhr_transit/core/error/result.dart';
import 'package:ruhr_transit/core/network/dio_factory.dart';
import 'package:ruhr_transit/features/stop_search/data/efa_stop_remote_source.dart';
import 'package:ruhr_transit/features/stop_search/data/stop_repository_impl.dart';
import 'package:ruhr_transit/features/stop_search/domain/stop.dart';

import '../../../helpers/fake_http_adapter.dart';
import '../../../helpers/fixtures.dart';

void main() {
  late FakeHttpAdapter adapter;

  StopRepositoryImpl repositoryAnswering(
    Future<ResponseBody> Function(RequestOptions options) handler,
  ) {
    adapter = FakeHttpAdapter(handler);
    final dio = createEfaDio(baseUrl: 'https://efa.test/openservice')
      ..httpClientAdapter = adapter;
    return StopRepositoryImpl(EfaStopRemoteSource(dio));
  }

  Failure failureOf(Result<List<Stop>> result) => switch (result) {
    Err(:final failure) => failure,
    Ok() => fail('Expected Err, got $result'),
  };

  group('locationAt', () {
    test('asks for the place at a point, about 10 m exact', () async {
      final repository = repositoryAnswering(
        (_) async => textResponse(readEfaFixture('stopfinder_coord')),
      );

      final result = await repository.locationAt(
        latitude: 51.476312,
        longitude: 7.216498,
      );

      final uri = adapter.requests.single.uri;
      expect(uri.path, '/openservice/XML_STOPFINDER_REQUEST');
      expect(uri.queryParameters, {
        'outputFormat': 'rapidJSON',
        'type_sf': 'coord',
        // Longitude first.
        'name_sf': '7.2165:51.4763:WGS84[dd.ddddd]',
        'coordOutputFormat': 'WGS84[dd.ddddd]',
      });
      final address = (result as Ok<Stop?>).value!;
      expect(address.kind, LocationKind.address);
      expect(address.name, 'Kortumstr. 10');
      expect(address.fullName, 'Innenstadt (Bochum), Kortumstr. 10');
      expect(address.locality, 'Innenstadt (Bochum)');
      expect(address.id, startsWith('coord:'));
    });

    test('nothing there is Ok(null)', () async {
      final repository = repositoryAnswering(
        (_) async => textResponse(readEfaFixture('stopfinder_no_match')),
      );

      final result = await repository.locationAt(latitude: 0, longitude: 0);

      expect(result, isA<Ok<Stop?>>().having((r) => r.value, 'value', null));
    });

    test('offline is a NetworkFailure', () async {
      final repository = repositoryAnswering(
        (options) async => throw DioException.connectionError(
          requestOptions: options,
          reason: 'offline',
        ),
      );

      final result = await repository.locationAt(latitude: 51, longitude: 7);

      expect(
        result,
        isA<Err<Stop?>>().having(
          (r) => r.failure,
          'failure',
          isA<NetworkFailure>(),
        ),
      );
    });
  });

  test('sends a stop finder request and maps the response', () async {
    final repository = repositoryAnswering(
      (_) async => textResponse(readEfaFixture('stopfinder_bochum_hbf')),
    );

    final result = await repository.searchStops('Bochum Hbf');

    final uri = adapter.requests.single.uri;
    expect(uri.path, '/openservice/XML_STOPFINDER_REQUEST');
    expect(uri.queryParameters, {
      'outputFormat': 'rapidJSON',
      'type_sf': 'any',
      'name_sf': 'Bochum Hbf',
      'coordOutputFormat': 'WGS84[dd.ddddd]',
    });
    expect(result, isA<Ok<List<Stop>>>());
    expect((result as Ok<List<Stop>>).value, hasLength(3));
  });

  test('HTTP 500 becomes ServerFailure with the status code', () async {
    final repository = repositoryAnswering(
      (_) async => textResponse('oops', statusCode: 500),
    );

    final failure = failureOf(await repository.searchStops('Bochum'));

    expect(failure, isA<ServerFailure>().having((f) => f.code, 'code', 500));
  });

  test(
    'an EFA error message becomes ServerFailure with the EFA code',
    () async {
      final repository = repositoryAnswering(
        (_) async => textResponse(
          '{"systemMessages":[{"type":"error","code":-8010,"text":""}]}',
        ),
      );

      final failure = failureOf(await repository.searchStops('Bochum'));

      expect(
        failure,
        isA<ServerFailure>()
            .having((f) => f.code, 'code', -8010)
            .having((f) => f.message, 'message', isNull),
      );
    },
  );

  test('a timeout becomes TimeoutFailure', () async {
    final repository = repositoryAnswering(
      (options) => throw DioException.receiveTimeout(
        timeout: const Duration(seconds: 15),
        requestOptions: options,
      ),
    );

    expect(
      failureOf(await repository.searchStops('Bochum')),
      isA<TimeoutFailure>(),
    );
  });

  test('a connection error becomes NetworkFailure', () async {
    final repository = repositoryAnswering(
      (options) => throw DioException.connectionError(
        requestOptions: options,
        reason: 'Failed host lookup',
      ),
    );

    expect(
      failureOf(await repository.searchStops('Bochum')),
      isA<NetworkFailure>(),
    );
  });

  test('a body that is not JSON becomes ParseFailure', () async {
    final repository = repositoryAnswering(
      (_) async => textResponse('<html>maintenance</html>'),
    );

    expect(
      failureOf(await repository.searchStops('Bochum')),
      isA<ParseFailure>(),
    );
  });

  test('a new search cancels the one still running', () async {
    final firstResponse = Completer<ResponseBody>();
    final repository = repositoryAnswering(
      (options) => options.queryParameters['name_sf'] == 'Boc'
          ? firstResponse.future
          : Future.value(textResponse(readEfaFixture('stopfinder_bochum_hbf'))),
    );

    final first = repository.searchStops('Boc');
    final second = await repository.searchStops('Bochum Hbf');
    // The server answering late must not turn the cancel into a success.
    firstResponse.complete(textResponse('{"locations":[]}'));

    expect(failureOf(await first), isA<CancelledFailure>());
    expect(second, isA<Ok<List<Stop>>>());
  });

  group('a town as the best match', () {
    Map<String, Object?> stop(
      String id,
      String name,
      String short, {
      required String town,
      bool best = false,
      List<int> classes = const [13],
    }) => {
      'id': id,
      'productClasses': classes,
      'name': name,
      'disassembledName': short,
      'type': 'stop',
      'coord': [51.36, 6.17],
      'isBest': best,
      'matchQuality': best ? 250 : 240,
      'parent': {'id': 'placeID:1', 'name': town, 'type': 'locality'},
    };

    // As VRR answered live for "Venlo" and "Venlo Bf" (trimmed).
    final venlo = jsonEncode({
      'locations': [
        {
          'id': 'suburbID:27006983:1:Venlo',
          'name': 'Venlo',
          'type': 'suburb',
          'isBest': true,
          'matchQuality': 250,
          'parent': {'id': 'placeID:1', 'name': 'Venlo', 'type': 'locality'},
        },
        stop(
          'de:05111:1',
          'Düsseldorf, Venloer Straße',
          'Venloer Straße',
          town: 'Düsseldorf',
        ),
      ],
    });
    final venloBf = jsonEncode({
      'locations': [
        stop(
          'NL:S:br',
          'Venlo, Venlo, Blerick Bf',
          'Venlo, Blerick Bf',
          town: 'Venlo',
        ),
        stop('NL:S:vl', 'Venlo, Bf', 'Bf', town: 'Venlo', best: true),
        stop('de:08111:6118', 'Stuttgart, Hbf', 'Hbf', town: 'Stuttgart'),
      ],
    });

    test("puts the town's stations first, only those in the town", () async {
      final repository = repositoryAnswering(
        (options) async => textResponse(
          options.queryParameters['name_sf'] == 'Venlo Bf' ? venloBf : venlo,
        ),
      );

      final result = await repository.searchStops('Venlo');

      expect(
        [for (final r in adapter.requests) r.uri.queryParameters['name_sf']],
        ['Venlo', 'Venlo Bf'],
      );
      expect(
        [for (final stop in (result as Ok<List<Stop>>).value) stop.id],
        ['NL:S:vl', 'NL:S:br', 'de:05111:1'],
      );
    });

    test('keeps the first answer when the second fails', () async {
      final repository = repositoryAnswering(
        (options) async => options.queryParameters['name_sf'] == 'Venlo Bf'
            ? textResponse('oops', statusCode: 500)
            : textResponse(venlo),
      );

      final result = await repository.searchStops('Venlo');

      expect(
        [for (final stop in (result as Ok<List<Stop>>).value) stop.id],
        ['de:05111:1'],
      );
    });

    test('a district tries its town in brackets', () async {
      // As VRR answered live for "Maastricht" and "Maastricht Bf" (trimmed).
      final maastricht = jsonEncode({
        'locations': [
          {
            'id': 'suburbID:1:Scharn',
            'name': 'Scharn (Maastricht)',
            'type': 'suburb',
            'isBest': true,
            'matchQuality': 250,
            'parent': {
              'id': 'placeID:2',
              'name': 'Scharn (Maastricht)',
              'type': 'locality',
            },
          },
        ],
      });
      final maastrichtBf = jsonEncode({
        'locations': [
          stop(
            'NL:S:mtn',
            'Maastricht, Noord Bf',
            'Noord Bf',
            town: 'Maastricht',
          ),
          stop(
            'NL:S:mt',
            'Maastricht, Bf',
            'Bf',
            town: 'Maastricht',
            best: true,
          ),
        ],
      });
      final repository = repositoryAnswering(
        (options) async =>
            textResponse(switch (options.queryParameters['name_sf']) {
              'Maastricht' => maastricht,
              'Maastricht Bf' => maastrichtBf,
              _ => '{"locations":[]}',
            }),
      );

      final result = await repository.searchStops('Maastricht');

      expect(
        [for (final r in adapter.requests) r.uri.queryParameters['name_sf']],
        ['Maastricht', 'Scharn (Maastricht) Bf', 'Maastricht Bf'],
      );
      expect(
        [for (final stop in (result as Ok<List<Stop>>).value) stop.id],
        ['NL:S:mt', 'NL:S:mtn'],
      );
    });

    test('a town found by its own name does not try the brackets', () async {
      final repository = repositoryAnswering(
        (options) async => textResponse(
          options.queryParameters['name_sf'] == 'Venlo Bf' ? venloBf : venlo,
        ),
      );

      await repository.searchStops('Venlo');

      expect(adapter.requests, hasLength(2));
    });

    test('stations with trains come before bus stops', () async {
      // As VRR answered live for "Passau Bf" (trimmed): the bus stop
      // Bahnhofstraße is its best match, the Hauptbahnhof is not.
      final passau = jsonEncode({
        'locations': [
          {
            'id': 'suburbID:1:Walding',
            'name': 'Walding (Passau)',
            'type': 'suburb',
            'isBest': true,
            'matchQuality': 250,
          },
        ],
      });
      final passauBf = jsonEncode({
        'locations': [
          stop(
            'de:09262:1',
            'Passau, Hauptbahnhof',
            'Hauptbahnhof',
            town: 'Passau',
            classes: [13, 5],
          ),
          stop(
            'de:09262:2',
            'Passau, Passau, Bahnhofstraße',
            'Passau, Bahnhofstraße',
            town: 'Passau',
            best: true,
            classes: [5],
          ),
        ],
      });
      final repository = repositoryAnswering(
        (options) async =>
            textResponse(switch (options.queryParameters['name_sf']) {
              'Passau' => passau,
              'Passau Bf' => passauBf,
              _ => '{"locations":[]}',
            }),
      );

      final result = await repository.searchStops('Passau');

      expect(
        [for (final stop in (result as Ok<List<Stop>>).value) stop.id],
        ['de:09262:1', 'de:09262:2'],
      );
    });

    test('a stop as the best match asks only once', () async {
      final repository = repositoryAnswering(
        (_) async => textResponse(readEfaFixture('stopfinder_bochum_hbf')),
      );

      await repository.searchStops('Bochum Hbf');

      expect(adapter.requests, hasLength(1));
    });
  });
}
