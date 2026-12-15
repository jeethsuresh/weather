import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:local_weather/controller.dart';
import 'package:local_weather/location.dart';
import 'package:local_weather/main.dart';
import 'package:local_weather/models.dart';
import 'package:local_weather/repository.dart';
import 'package:local_weather/ui/forecast_cards.dart';
import 'package:local_weather/ui/forecast_chart_data.dart';
import 'package:local_weather/ui/weather_screen.dart';
import 'package:local_weather/weather_api.dart';
import 'package:local_weather/widget_data.dart';
import 'package:timezone/data/latest.dart' as tzdata;

import 'compact_test.dart' show loadFonts;
import 'gravitas_navigation_test.dart' show back, forward;
import 'support.dart';

const seattle = Place(
  name: 'Seattle',
  country: 'US',
  region: 'Washington',
  latitude: 47.6,
  longitude: -122.3,
  timezone: 'America/Los_Angeles',
);

class DeniedLocation implements LocationLookup {
  int requests = 0;
  LocationIssue? settingsOpened;
  @override
  Future<Place> locate({bool requestPermission = true}) async {
    requests++;
    throw const LocationFailure(
      LocationIssue.deniedForever,
      'Permission is off.',
    );
  }

  @override
  Future<void> openSettings(LocationIssue issue) async {
    settingsOpened = issue;
  }
}

void main() {
  tzdata.initializeTimeZones();
  setUpAll(loadFonts);
  final now = DateTime.utc(2026, 11, 1, 5, 30);
  Forecast weather({
    WeatherSource source = WeatherSource.canada,
    DateTime? observedAt,
    DateTime? fetchedAt,
    List<DayForecast> days = const [],
    List<WeatherAlert> alerts = const [],
    String? notice,
    String summary = 'Clear sky',
  }) => Forecast(
    source: source,
    observedAt: observedAt ?? now,
    fetchedAt: fetchedAt ?? now,
    temperature: 10,
    summary: summary,
    days: days,
    alerts: alerts,
    notice: notice,
    hours: [
      HourForecast(
        time: now.add(const Duration(minutes: 30)),
        temperature: 9,
        summary: 'Clear sky',
        rain: 25,
      ),
      HourForecast(
        time: now.add(const Duration(hours: 2)),
        temperature: 12,
        summary: 'Partly cloudy',
        rain: 75,
      ),
    ],
  );

  late WeatherController controller;
  late WeatherRepository repository;
  Future<void> setup(
    WidgetTester tester,
    Forecast forecast, {
    Size size = const Size(390, 844),
    Settings settings = const Settings(),
    LocationLookup? location,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final store = MemoryStore();
    repository = WeatherRepository(
      store,
      WeatherApi(
        StubTransport((_) async => throw const WeatherException('Offline')),
        store,
        clock: () => now,
      ),
    );
    await repository.saveSettings(settings);
    await repository.saveForecast(settings, forecast);
    controller = WeatherController(
      repository,
      publish: (_, _, _) async {},
      schedule: (_) async {},
      locationLookup: location,
    );
    await tester.pumpWidget(DaybreakApp(controller: controller));
    addTearDown(() async {
      await tester.pumpWidget(const SizedBox());
      controller.dispose();
    });
    await tester.pumpAndSettle();
  }

  for (final size in [const Size(390, 844), const Size(390, 406)]) {
    testWidgets('official alert status comes before the hero at $size', (
      tester,
    ) async {
      const link = 'https://weather.gc.ca/warnings/report_e.html?test';
      await setup(
        tester,
        weather(
          alerts: [
            WeatherAlert('Expired flood watch', '', expires: now),
            WeatherAlert(
              'Snow squall warning',
              'Avoid unnecessary trips',
              severity: 'Severe',
              url: link,
              expires: now.add(const Duration(hours: 2)),
            ),
          ],
        ),
        size: size,
      );
      final status = find.text('1 active official alert');
      expect(status, findsOneWidget);
      expect(find.textContaining('Expired flood'), findsNothing);
      expect(find.text('Severe · Snow squall warning'), findsOneWidget);
      expect(
        tester.getBottomLeft(find.text('Environment Canada').first).dy,
        lessThan(tester.getTopLeft(status).dy),
      );
      expect(
        tester.getBottomLeft(status).dy,
        lessThan(tester.getTopLeft(find.byType(CurrentWeatherCard)).dy),
      );
      MethodCall? opened;
      const actions = MethodChannel('dev.jeeth.daybreak/actions');
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(actions, (
        call,
      ) async {
        opened = call;
        return null;
      });
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          actions,
          null,
        ),
      );
      final details = find.text('View official details');
      await tester.ensureVisible(details);
      await tester.tap(details);
      expect(opened?.method, 'openLink');
      expect(opened?.arguments, {'url': link});
    });

    testWidgets(
      'fallback, date expiry and fresh fetch of old conditions at $size',
      (tester) async {
        await setup(
          tester,
          weather(
            source: WeatherSource.openMeteo,
            notice:
                'Environment Canada is unavailable. Automatic switched to Open-Meteo.',
            observedAt: now.subtract(const Duration(hours: 4)),
            days: const [
              DayForecast(
                label: 'Saturday',
                date: '2026-10-31',
                summary: 'Expired day',
              ),
            ],
          ),
          size: size,
        );
        expect(find.text('Open-Meteo').first, findsOneWidget);
        expect(find.text('Official alerts unavailable'), findsOneWidget);
        expect(find.text('Conditions estimate is old'), findsOneWidget);
        expect(
          find.textContaining('Fetched Sun, Nov 1 · 1:30 AM EDT'),
          findsOneWidget,
        );
        expect(find.textContaining('Saved forecast · fetched'), findsNothing);
        final expired = find.text(
          'Your saved daily forecast has ended. Refresh when you’re online.',
        );
        await tester.scrollUntilVisible(
          expired,
          100,
          scrollable: find.byType(Scrollable).first,
        );
        expect(expired, findsOneWidget);
        expect(find.text('Expired day'), findsNothing);
      },
    );
  }

  test('daily expiry uses city midnight after the 25-hour DST day', () {
    final forecast = weather(
      days: const [
        DayForecast(
          label: 'Sunday',
          date: '2026-11-01',
          summary: 'Sunday forecast',
        ),
        DayForecast(
          label: 'Monday',
          date: '2026-11-02',
          summary: 'Monday forecast',
        ),
      ],
    );
    expect(
      upcomingForecastDays(
        forecast,
        Place.toronto,
        DateTime.utc(2026, 11, 2, 4, 59),
      ),
      hasLength(2),
    );
    expect(
      upcomingForecastDays(
        forecast,
        Place.toronto,
        DateTime.utc(2026, 11, 2, 5),
      ).single.label,
      'Monday',
    );
    expect(
      upcomingForecastDays(forecast, seattle, DateTime.utc(2026, 11, 2, 5)),
      hasLength(2),
    );
  });

  test(
    'provider availability reaches caches and widgets, including an empty feed',
    () {
      final canada = fixture('canada');
      expect(parseCanada(canada, now).officialAlertsAvailable, isTrue);
      canada['properties'].remove('warnings');
      expect(parseCanada(canada, now).officialAlertsAvailable, isFalse);
      for (final features in [
        <String, dynamic>{},
        {'features': []},
      ]) {
        final value = parseNws(
          fixture('nws_hourly'),
          fixture('nws_daily'),
          features,
          seattle,
          now,
        );
        expect(value.officialAlertsAvailable, features.containsKey('features'));
        expect(
          Forecast.fromJson(value.toJson()).officialAlertsAvailable,
          value.officialAlertsAvailable,
        );
        expect(
          widgetPayload(
            const Settings(),
            value,
            now,
          )['officialAlertsAvailable'],
          value.officialAlertsAvailable,
        );
      }
    },
  );

  testWidgets(
    'offline city navigation restores source and hour without replaying location access',
    (tester) async {
      final location = DeniedLocation();
      final toronto = weather(
        source: WeatherSource.openMeteo,
        summary: 'Toronto conditions',
      );
      const initial = Settings(
        source: WeatherSource.openMeteo,
        recentPlaces: [seattle],
        citySources: {'47.600,-122.300': WeatherSource.nws},
      );
      await setup(tester, toronto, settings: initial, location: location);
      await repository.saveForecast(
        const Settings(place: seattle, source: WeatherSource.nws),
        weather(source: WeatherSource.nws, summary: 'Seattle conditions'),
      );
      expect(find.text('Official alerts unavailable'), findsOneWidget);
      final strip = tester.widget<HourlyForecastStrip>(
        find.byType(HourlyForecastStrip),
      );
      strip.onSelected!(strip.hours.last);
      await tester.pumpAndSettle();
      expect(find.text('Now'), findsOneWidget);
      await tester.tap(find.text('Toronto'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Use current location'));
      await tester.pumpAndSettle();
      expect(find.text('Permission is off.'), findsOneWidget);
      await tester.tap(find.text('Open app permissions'));
      expect(location.settingsOpened, LocationIssue.deniedForever);
      expect(controller.settings.place.name, 'Toronto');
      expect(controller.forecast?.summary, toronto.summary);
      expect(find.text('Recent cities'), findsOneWidget);
      await tester.tap(find.text('Seattle'));
      expect(controller.settings.place.name, 'Seattle');
      expect(controller.forecast?.summary, isNot('Toronto conditions'));
      await tester.pumpAndSettle();
      expect(controller.settings.source, WeatherSource.nws);
      expect(find.text('Now'), findsNothing);
      expect(find.text('No active official alerts'), findsOneWidget);
      await back(tester);
      expect(controller.settings.place.name, 'Toronto');
      expect(controller.settings.source, WeatherSource.openMeteo);
      expect(find.text('Now'), findsOneWidget);
      await forward(tester);
      expect(controller.settings.place.name, 'Seattle');
      expect(controller.settings.source, WeatherSource.nws);
      expect(find.text('Now'), findsNothing);
      expect(location.requests, 1);
      expect(
        (await repository.settings()).recentPlaces.map((place) => place.name),
        ['Seattle', 'Toronto'],
      );
    },
  );

  testWidgets('saved forecast keeps original local fetch time', (tester) async {
    await setup(
      tester,
      weather(fetchedAt: now.subtract(const Duration(hours: 2))),
    );
    expect(
      find.textContaining('Saved forecast · fetched Sun, Nov 1 · 11:30 PM'),
      findsNothing,
    );
    expect(
      find.textContaining(
        'Saved forecast · fetched Sat, Oct 31 · 11:30 PM EDT',
      ),
      findsOneWidget,
    );
    expect(find.text('No active alerts in the saved forecast'), findsOneWidget);
  });
  testWidgets(
    'desktop shortcuts open a focused city search and settings at short sizes',
    (tester) async {
      await setup(tester, weather(), size: const Size(1120, 540));
      expect(tester.getSize(find.byType(CustomScrollView)).width, 860);
      Future<void> shortcut(LogicalKeyboardKey key) async {
        await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
        await tester.sendKeyEvent(key);
        await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
        await tester.pumpAndSettle();
      }

      await shortcut(LogicalKeyboardKey.keyL);
      expect(find.byType(Dialog), findsOneWidget);
      expect(find.byType(PlaceSheet), findsOneWidget);
      expect(
        tester
            .widget<EditableText>(find.byType(EditableText))
            .focusNode
            .hasFocus,
        isTrue,
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      await shortcut(LogicalKeyboardKey.comma);
      expect(find.byType(SettingsSheet), findsOneWidget);
      expect(find.text('Weather source for Toronto'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
    variant: TargetPlatformVariant({TargetPlatform.linux}),
  );
}
