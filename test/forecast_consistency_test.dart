import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:local_weather/controller.dart';
import 'package:local_weather/main.dart';
import 'package:local_weather/models.dart';
import 'package:local_weather/repository.dart';
import 'package:local_weather/ui/forecast_cards.dart';
import 'package:local_weather/ui/forecast_chart_data.dart';
import 'package:local_weather/ui/sky_weather.dart';
import 'package:local_weather/ui/weather_charts.dart';
import 'package:local_weather/weather_api.dart';
import 'package:local_weather/widget_data.dart';
import 'package:timezone/data/latest.dart' as tzdata;

import 'compact_test.dart' show loadFonts;
import 'support.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  tzdata.initializeTimeZones();
  setUpAll(loadFonts);

  // Abridged on-143 feed at 9:03 PM in York. The next forecast was issued
  // before the observation and is genuinely three degrees warmer.
  final now = DateTime.utc(2026, 12, 27, 2, 3);
  const settings = Settings();
  final forecast = parseCanada(fixture('canada_evening'), now);
  final first = DateTime.utc(2026, 12, 27, 3);

  test('hourly issue time survives caching and uses the place calendar', () {
    final cached = Forecast.fromJson(jsonDecode(jsonEncode(forecast.toJson())));
    expect(cached.currentIsForecast, isFalse);
    expect(hourlyIssueLabel(cached, settings.place, now), 'ISSUED 3:30 PM');
    expect(
      hourlyIssueLabel(
        cached,
        settings.place,
        now.add(const Duration(hours: 3)),
      ),
      'ISSUED Dec 26, 3:30 PM',
    );
    final old = Forecast.fromJson(forecast.toJson()..remove('hourlyIssuedAt'));
    expect(hourlyIssueLabel(old, settings.place, now), isNull);
    expect(
      hourlyIssueLabel(cached, settings.place, DateTime.utc(2026, 12, 26)),
      isNull,
    );
  });

  test(
    'the graph and strip exclude observations even when the city forecast jumps',
    () {
      for (final at in [
        now,
        now.subtract(const Duration(minutes: 5)),
        now.add(const Duration(hours: 1)),
      ]) {
        final range = upcomingChartRange(at);
        final hours = range.hoursFrom(forecast);
        expect(hours, forecast.upcoming(at));
        expect(
          hours.any((h) => h.temperature == forecast.temperature),
          isFalse,
        );
      }
      expect(forecast.hours.first.time, first);
    },
  );

  test(
    'app and widget skip past and exact hours and keep the 24h endpoint',
    () {
      final f = Forecast.fromJson(
        forecast.toJson()
          ..['hours'] = [
            for (var i = 25; i >= -1; i--)
              HourForecast(
                time: first.add(Duration(hours: i)),
                temperature: i.toDouble(),
                summary: 'Clear',
              ).toJson(),
          ],
      );
      for (final at in [first, first.add(const Duration(minutes: 3))]) {
        final hours = upcomingChartHours(f, at);
        expect(
          hours.map((h) => h.temperature),
          List.generate(24, (i) => i + 1),
        );
        final payload = widgetPayload(settings, f, at);
        expect(payload['kind'], 'sun');
        expect(
          (payload['hours'] as List).map((h) => h['timestamp']),
          hours.map((h) => h.time.millisecondsSinceEpoch),
        );
      }
    },
  );

  test('mainly clear differs from mainly cloudy and mixed precipitation', () {
    expect(conditionKind('Mainly Clear'), 'sun');
    expect(conditionKind('Mainly sunny'), 'sun');
    expect(conditionKind('A few clouds'), 'sun');
    expect(conditionKind('Mainly cloudy'), 'cloud');
    expect(conditionKind('Partly cloudy'), 'partly');
    expect(conditionKind('Mainly sunny with a chance of showers'), 'rain');
  });

  testWidgets(
    'York observation, next forecast and overnight low stay distinct',
    (tester) async {
      tester.view.devicePixelRatio = 2.625;
      tester.view.physicalSize = const Size(1080, 2640);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final store = MemoryStore();
      store.values[settings.cacheKey] = jsonEncode(forecast.toJson());
      final api = WeatherApi(
        StubTransport((_) async => fixture('canada_evening')),
        store,
        clock: () => now,
      );
      final controller = WeatherController(
        WeatherRepository(store, api),
        publish: (_, _, _) async {},
        schedule: (_) async {},
      );
      addTearDown(controller.dispose);
      await tester.pumpWidget(DaybreakApp(controller: controller));
      await tester.pumpAndSettle();

      final hero = find.byType(CurrentWeatherCard);
      final pip = find.byKey(ValueKey('hour-pip-${first.toIso8601String()}'));
      Color? highlight() =>
          tester
              .widget<Container>(
                find
                    .descendant(of: pip, matching: find.byType(Container))
                    .first,
              )
              .color;
      WeatherChart chart() =>
          tester.widget<WeatherChart>(find.byType(WeatherChart));
      expect(find.text('Observed at 9:00 PM'), findsOneWidget);
      expect(
        find.descendant(of: hero, matching: find.text('2°')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: hero, matching: find.byType(MoonDisc)),
        findsOneWidget,
      );
      expect(find.text('ISSUED 3:30 PM'), findsOneWidget);
      expect(find.text('24h high'), findsOneWidget);
      expect(find.text('24h low'), findsOneWidget);
      expect(chart().hours.first.temperature, 5);
      expect(chart().hours.first.time, first);
      expect(
        chart().hours,
        tester
            .widget<HourlyForecastStrip>(find.byType(HourlyForecastStrip))
            .hours,
      );
      expect(chart().high, 5);
      expect(chart().low, 0);
      expect(
        find.descendant(of: pip, matching: find.text('5°')),
        findsOneWidget,
      );
      expect(highlight(), Colors.transparent);
      final tonight = find.byKey(const ValueKey('forecast-day-0'));
      for (final label in ['Tonight', 'Low', '0°']) {
        expect(
          find.descendant(of: tonight, matching: find.text(label)),
          findsOneWidget,
        );
      }
      expect(
        find.descendant(of: tonight, matching: find.text('—')),
        findsNothing,
      );
      expect(
        find.bySemanticsLabel(
          'Sunday · Dec 27, Chance of showers or drizzle, high 4°, low 2°',
        ),
        findsOneWidget,
      );

      await tester.tap(pip);
      await tester.pumpAndSettle();
      expect(highlight(), isNot(Colors.transparent));
      expect(chart().selectedTime, first);
      expect(find.textContaining('Sat 10:00 PM'), findsOneWidget);
      await tester.tap(find.text('Now'));
      await tester.pumpAndSettle();
      expect(highlight(), Colors.transparent);
      expect(chart().selectedTime, isNull);
      await tester.tap(find.byType(WeatherChart));
      await tester.pumpAndSettle();
      expect(find.text('Precipitation · 10:00 PM'), findsOneWidget);
      expect(chart().hours.first.time, first);
      expect(chart().hours.first.rain, 10);
      expect(chart().selectedTime, isNull);

      tester.view.physicalSize = const Size(1056, 1066);
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        pip,
        100,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('ISSUED 3:30 PM'), findsOneWidget);
      expect(highlight(), Colors.transparent);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );
}
