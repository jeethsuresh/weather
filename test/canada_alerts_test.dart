import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:local_weather/controller.dart';
import 'package:local_weather/models.dart';
import 'package:local_weather/repository.dart';
import 'package:local_weather/weather_api.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'support.dart';

const event = '161334264349016712202612240503';
const report = 'https://weather.gc.ca/warnings/report_e.html?on61#$event';
const statement =
    'Windy conditions.\n\nWhat:\nStrong gusts.\n\nWhen:\nTonight.';
final now = DateTime.utc(2026, 10, 18, 16, 30);

Json warning({String url = report, String? text}) => {
  'description': {'en': 'SPECIAL WEATHER STATEMENT'},
  'type': {'en': 'statement'},
  'url': {'en': url},
  'expiryTime': {'en': '2026-10-18T22:00:00Z'},
  if (text != null) 'text': {'en': text},
};

Json city(List<Json> warnings) {
  final data = fixture('canada');
  data['properties']['warnings'] = warnings;
  return data;
}

Json bulletin({
  String id = event,
  String text = statement,
  String status = 'continued',
  String expiry = '2026-10-18T22:00:00.012Z',
}) => {
  'id': '${id}_fea1-1185',
  'properties': {
    'alert_name_en': 'special weather statement',
    'status_en': status,
    'expiration_datetime': expiry,
    'alert_text_en': text,
    'alert_text_fr': 'Autre texte',
  },
};

void main() {
  setUpAll(tzdata.initializeTimeZones);

  test(
    'one station lookup matches event IDs and caches text and links',
    () async {
      final store = MemoryStore();
      final http = StubTransport((uri) async {
        if (uri.path.endsWith('/on-143')) {
          return city([warning(), warning(url: '${report}1')]);
        }
        return {
          'features': [
            bulletin(
              id: '${event}1',
              text: 'Another statement.',
              status: 'issued',
            ),
            bulletin(text: statement.replaceAll('\n', '\r\n')),
          ],
        };
      });
      final repo = WeatherRepository(
        store,
        WeatherApi(http, store, clock: () => now),
      );
      const settings = Settings();
      final f = await repo.refresh(settings);
      expect(f.source, WeatherSource.canada);
      expect(http.calls, hasLength(3));
      final request = http.calls.singleWhere(
        (uri) => uri.path.contains('weather-alerts'),
      );
      expect(request.origin, 'https://api.weather.gc.ca');
      expect(request.path, '/collections/weather-alerts/items');
      expect(
        request.queryParameters['filter'],
        'INTERSECTS(geometry,POINT(-79.38 43.65))',
      );
      expect(f.alerts.map((a) => a.detail), [statement, 'Another statement.']);
      final cached = (await repo.refresh(settings)).alerts.first;
      expect(http.calls, hasLength(3));
      expect(cached.type, 'statement');
      expect(cached.sourceUrl.toString(), report);
      expect(cached.expires, DateTime.utc(2026, 10, 18, 22));
      expect(cached.detail, statement);
    },
  );

  test(
    'inline, expired and untrusted alerts need no alert detail request',
    () async {
      final http = StubTransport(
        (_) async => city([
          warning(text: 'Already present.'),
          warning()..['expiryTime'] = now.toIso8601String(),
          warning(url: 'https://weather.gc.ca.example.org/#$event'),
          warning(url: 'http://weather.gc.ca/#$event'),
        ]),
      );
      final result = await WeatherApi(
        http,
        MemoryStore(),
        clock: () => now,
      ).canada(Place.toronto);
      expect(http.calls.map((uri) => uri.path), [
        '/collections/citypageweather-realtime/items/on-143',
        '/collections/prognos-hrdps-realtime/items',
      ]);
      expect(result.alerts, hasLength(3));
      expect(result.alerts.first.detail, 'Already present.');
      expect(
        result.alerts.skip(1).every((alert) => alert.sourceUrl == null),
        isTrue,
      );
    },
  );

  test(
    'failed, ambiguous, expired or ended details keep the original forecast and link',
    () async {
      for (final features in [
        null,
        'malformed',
        [
          null,
          {'id': 1},
        ],
        [bulletin(id: '${event}2')],
        [bulletin(), bulletin(text: 'A different area.')],
        [bulletin(status: 'ended')],
        [bulletin(expiry: now.toIso8601String())],
        [bulletin(text: '  ')],
      ]) {
        final http = StubTransport((uri) async {
          if (uri.path.endsWith('/on-143')) return city([warning()]);
          if (features == null) throw const WeatherException('offline');
          return {'features': features};
        });
        final f = await WeatherApi(
          http,
          MemoryStore(),
          clock: () => now,
        ).fetch(const Settings());
        expect(f.source, WeatherSource.canada);
        expect(f.alerts.single.detail, isEmpty);
        expect(f.alerts.single.sourceUrl.toString(), report);
        expect(f.alerts.single.title, 'SPECIAL WEATHER STATEMENT');
      }
    },
  );

  test('an installed link-only cache gets text on first launch', () async {
    final store = MemoryStore();
    final old = parseCanada(fixture('canada'), now).toJson();
    old['alerts'] = [
      {'title': 'SPECIAL WEATHER STATEMENT', 'detail': report},
    ];
    store.values[const Settings().cacheKey] = jsonEncode(old);
    final http = StubTransport(
      (uri) async =>
          uri.path.endsWith('/on-143')
              ? city([warning(text: report)])
              : {
                'features': [bulletin()],
              },
    );
    final repo = WeatherRepository(
      store,
      WeatherApi(http, store, clock: () => now),
    );
    final cached = (await repo.cached(const Settings()))!.alerts.single;
    expect(cached.detail, isEmpty);
    expect(cached.sourceUrl.toString(), report);
    final controller = WeatherController(
      repo,
      publish: (_, _, _) async {},
      schedule: (_) async {},
    );
    addTearDown(controller.dispose);
    await controller.initialize();
    expect(controller.forecast!.alerts.single.detail, statement);
  });
}
