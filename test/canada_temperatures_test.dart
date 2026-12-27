import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:local_weather/controller.dart';
import 'package:local_weather/main.dart';
import 'package:local_weather/models.dart';
import 'package:local_weather/repository.dart';
import 'package:local_weather/ui/forecast_cards.dart';
import 'package:local_weather/ui/forecast_chart_data.dart';
import 'package:local_weather/ui/weather_charts.dart';
import 'package:local_weather/weather_api.dart';
import 'package:local_weather/widget_data.dart';
import 'package:timezone/data/latest.dart' as tzdata;

import 'compact_test.dart' show loadFonts;
import 'support.dart';

// Temperatures from the Dec 26 York replay, Citypage on-143 and HRDPS CYYZ.
// Only the fields needed to reproduce the discrepancy are included.
final now = DateTime.utc(2026, 12, 27, 3, 16);
final run = DateTime.utc(2026, 12, 27);
final first = DateTime.utc(2026, 12, 27, 4);
const cityCelsius = [
  4,
  3,
  2,
  2,
  1,
  1,
  1,
  0,
  0,
  1,
  1,
  2,
  2,
  3,
  3,
  3,
  4,
  4,
  4,
  4,
  4,
  4,
  4,
  4,
];
const modelKelvin = [
  274.1,
  273.6,
  273.2,
  272.7,
  272.9,
  272.6,
  272.5,
  272.5,
  273.5,
  274.6,
  274.9,
  275.3,
  275.7,
  276.2,
  276.3,
  277.2,
  276.5,
  276.5,
  275.9,
  275.3,
  275.7,
  275.4,
  275.4,
  275.4,
];

Json city() {
  final data = fixture('canada_evening');
  final p = data['properties'];
  p['currentConditions'] = {
    'station': {
      'code': {'en': 'yyz'},
    },
    'timestamp': {'en': '2026-12-27T03:00:00Z'},
    'temperature': {
      'value': {'en': .8},
    },
    'condition': {'en': 'Mainly Clear'},
  };
  p['hourlyForecastGroup']['hourlyForecasts'] = [
    for (final (i, t) in cityCelsius.indexed)
      {
        'timestamp': first.add(Duration(hours: i)).toIso8601String(),
        'temperature': {
          'value': {'en': t},
        },
        if (i == 0) ...{
          'condition': {'en': 'A few clouds'},
          'lop': {
            'value': {'en': 10},
          },
        },
      },
  ];
  return data;
}

Json model({DateTime? reference}) => {
  'features': <Json>[
    for (final (i, k) in modelKelvin.indexed.toList().reversed)
      {
        'properties': {
          'ade_id': 'CYYZ',
          'variable': 'AirTemp',
          'unit': 'K',
          'reference_datetime': (reference ?? run).toIso8601String(),
          'forecast_datetime': first.add(Duration(hours: i)).toIso8601String(),
          'forecast_value': k,
        },
      },
  ],
};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  tzdata.initializeTimeZones();
  setUpAll(loadFonts);
  const settings = Settings();
  late MemoryStore store;
  late StubTransport http;
  late WeatherRepository repo;
  late DateTime clock;
  setUp(() {
    clock = now;
    store = MemoryStore();
    http = StubTransport(
      (uri) async => uri.path.endsWith('/on-143') ? city() : model(),
    );
    repo = WeatherRepository(
      store,
      WeatherApi(http, store, clock: () => clock),
    );
  });

  test(
    'uses a single matching run and caches its origin alongside the city issue',
    () async {
      final forecast = await repo.refresh(settings);
      final uri = http.calls.last;
      expect(uri.origin, 'https://api.weather.gc.ca');
      expect(uri.path, '/collections/prognos-hrdps-realtime/items');
      expect(uri.queryParameters['ade_id'], 'CYYZ');
      expect(uri.queryParameters['variable'], 'AirTemp');
      expect(uri.queryParameters['sortby'], '-reference_datetime');
      expect(uri.queryParameters.containsKey('bbox'), isFalse);
      expect(forecast.temperature, .8);
      expect(forecast.hours.length, 24);
      expect(forecast.hours.first.temperature, closeTo(.95, .0001));
      expect(forecast.hours.first.summary, 'A few clouds');
      expect(forecast.hours.first.rain, 10);
      expect(forecast.hours[1].rain, isNull);
      expect(forecast.days.first.low, 0);
      final saved = (await repo.cached(settings))!;
      expect(saved.hourlyIssuedAt, DateTime.utc(2026, 12, 26, 20, 30));
      expect(saved.temperatureModelRun, run);
      expect(hourlyIssueLabel(saved, settings.place, now), 'TEMP MODEL · 7 PM');
      expect(
        hourlyIssueLabel(
          saved,
          settings.place,
          now.add(const Duration(hours: 3)),
        ),
        'TEMP MODEL · Dec 26, 7 PM',
      );
      for (final payload in [
        widgetPayload(settings, saved, now),
        iosWidgetPayload(settings, saved, now),
      ]) {
        expect(payload['temperature'], '1°');
        expect(payload['hours'].first['temperatureText'], '1°');
        expect(payload['hours'].first['time'], '11pm');
        expect(payload['hours'].first['rain'], '10%');
      }
    },
  );

  test(
    'ignores old, future, mixed, incomplete, ambiguous and malformed runs',
    () {
      final original = city();
      for (final input in <Json>[
        model(reference: run.subtract(const Duration(hours: 6))),
        model(reference: run.add(const Duration(hours: 6))),
        {'features': 'invalid'},
        {
          'features': [null, {}, 42],
        },
        model()..['features'].removeLast(),
        model()..['features'].last['properties']['ade_id'] = 'CYTZ',
        model()..['features'].last['properties']['unit'] = 'C',
        model()..['features'].last['properties']['variable'] = 'DewPoint',
        model()..['features'].last['properties']['forecast_value'] = double.nan,
        model()
          ..['features'].last['properties']['forecast_datetime'] = 'invalid',
        model()..['features'].last['properties']['forecast_value'] = 4,
        model()
          ..['features'].add({
            'properties': {
              ...model()['features'].last['properties'],
              'forecast_value': 290,
            },
          }),
      ]) {
        final f = parseCanada(original, now, temperatureData: input);
        expect(f.temperatureModelRun, isNull);
        expect(f.hours.map((h) => h.temperature), cityCelsius);
        expect(hourlyIssueLabel(f, settings.place, now), 'ISSUED 3:30 PM');
      }
    },
  );

  test('newest complete run wins regardless of response order', () {
    final feature = city();
    feature['properties']['hourlyForecastGroup'].remove('timestamp');
    final earlier = model(reference: run.subtract(const Duration(hours: 6)));
    earlier['features'].last['properties']['forecast_value'] = 280;
    final latest = model();
    final data = {
      'features': [...earlier['features'], ...latest['features']],
    };
    expect(
      parseCanada(feature, now, temperatureData: data).temperatureModelRun,
      run,
    );
    data['features']!.removeLast();
    final f = parseCanada(feature, now, temperatureData: data);
    expect(f.temperatureModelRun, run.subtract(const Duration(hours: 6)));
    expect(f.hours.first.temperature, closeTo(6.85, .0001));
  });

  test(
    'an unavailable station forecast keeps the city bulletin and observation',
    () async {
      final transport = StubTransport((uri) async {
        if (uri.path.endsWith('/on-143')) return city();
        throw const WeatherException('unavailable');
      });
      final f = await WeatherApi(
        transport,
        store,
        clock: () => now,
      ).fetch(settings);
      expect(f.source, WeatherSource.canada);
      expect(f.temperature, .8);
      expect(f.hours.first.temperature, 4);
      expect(transport.calls, hasLength(2));
      expect(
        transport.calls.every((u) => u.host == 'api.weather.gc.ca'),
        isTrue,
      );
    },
  );

  test(
    'old installations refresh once, then recheck on resume after 15 minutes',
    () async {
      final legacy =
          parseCanada(city(), now).toJson()
            ..remove('temperatureModelRun')
            ..remove('hourlyIssuedAt');
      store.values[settings.cacheKey] = jsonEncode(legacy);
      expect((await repo.cached(settings))!.hours.first.temperature, 4);
      expect((await repo.refresh(settings)).temperatureModelRun, run);
      clock = now.add(const Duration(minutes: 14));
      await repo.refresh(settings);
      expect(http.calls, hasLength(2));
      clock = now.add(const Duration(minutes: 15));
      await repo.refresh(settings);
      expect(http.calls, hasLength(4));
    },
  );

  testWidgets(
    'York 10:16 PM graph, selected hour and high agree on both displays',
    (tester) async {
      tester.view.devicePixelRatio = 2.625;
      tester.view.physicalSize = const Size(1080, 2640);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final controller = WeatherController(
        repo,
        publish: (_, _, _) async {},
        schedule: (_) async {},
      );
      addTearDown(controller.dispose);
      await tester.pumpWidget(DaybreakApp(controller: controller));
      await tester.pumpAndSettle();
      final hero = find.byType(CurrentWeatherCard);
      final pip = find.byKey(ValueKey('hour-pip-${first.toIso8601String()}'));
      for (final size in [const Size(1080, 2640), const Size(1056, 1066)]) {
        tester.view.physicalSize = size;
        await tester.pumpAndSettle();
        final chart = tester.widget<WeatherChart>(find.byType(WeatherChart));
        expect(chart.hours.first.time, first);
        expect(chart.hours.first.temperature, closeTo(.95, .0001));
        expect(
          chart.hours[1].temperature,
          lessThan(chart.hours.first.temperature),
        );
        expect(chart.high, closeTo(4.05, .0001));
        expect(chart.low, closeTo(-.65, .0001));
        expect(find.text('Sun 2PM'), findsOneWidget);
        expect(find.text('Sun 5AM'), findsOneWidget);
        expect(find.text('Observed at 10:00 PM'), findsOneWidget);
        expect(
          find.descendant(of: hero, matching: find.text('1°')),
          findsOneWidget,
        );
        await tester.ensureVisible(pip);
        await tester.pumpAndSettle();
        expect(find.text('TEMP MODEL · 7 PM'), findsOneWidget);
        expect(
          find.descendant(of: pip, matching: find.text('1°')),
          findsOneWidget,
        );
        expect(
          tester
              .widget<HourlyForecastStrip>(find.byType(HourlyForecastStrip))
              .hours,
          chart.hours,
        );
        await tester.tap(pip);
        await tester.pumpAndSettle();
        await tester.scrollUntilVisible(
          hero,
          -100,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();
        expect(find.textContaining('Sat 11:00 PM'), findsOneWidget);
        expect(
          find.descendant(of: hero, matching: find.text('1°')),
          findsOneWidget,
        );
        await tester.tap(find.text('Now'));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      }
      await tester.pumpWidget(const SizedBox());
    },
  );
}
