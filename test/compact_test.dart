import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:local_weather/controller.dart';
import 'package:local_weather/main.dart';
import 'package:local_weather/location.dart';
import 'package:local_weather/ui/weather_screen.dart';
import 'dart:async';
import 'package:local_weather/models.dart';
import 'package:local_weather/repository.dart';
import 'package:local_weather/ui/compact_weather.dart';
import 'package:local_weather/ui/forecast_cards.dart';
import 'package:local_weather/ui/weather_charts.dart';
import 'package:local_weather/weather_api.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'support.dart';

Future<void> loadFonts() async {
  final packages =
      jsonDecode(
            File('.dart_tool/package_config.json').readAsStringSync(),
          )['packages']
          as List;
  final root = Uri.parse(
    '${packages.firstWhere((p) => p['name'] == 'flutter')['rootUri']}/',
  );
  for (final family in ['Roboto', 'MaterialIcons']) {
    final loader = FontLoader(family);
    final files =
        family == 'Roboto'
            ? [
              'Roboto-Regular.ttf',
              'Roboto-Light.ttf',
              'Roboto-Medium.ttf',
              'Roboto-Bold.ttf',
            ]
            : ['MaterialIcons-Regular.otf'];
    for (final file in files) {
      loader.addFont(
        Future.value(
          ByteData.sublistView(
            await File.fromUri(
              root.resolve('../../bin/cache/artifacts/material_fonts/$file'),
            ).readAsBytes(),
          ),
        ),
      );
    }
    await loader.load();
  }
}

WeatherController compactController({LocationLookup? locationLookup}) {
  final now = DateTime.now().toUtc();
  final start = DateTime.utc(now.year, now.month, now.day, now.hour + 1);
  final local = Place.toronto.local(now);
  final today = DateTime.utc(local.year, local.month, local.day);
  final f = Forecast(
    source: WeatherSource.canada,
    fetchedAt: now,
    observedAt: now,
    temperature: 16,
    summary: 'Mainly sunny',
    wind: 21,
    humidity: 43,
    feelsLike: 15,
    hours: List.generate(
      8,
      (i) => HourForecast(
        time: start.add(Duration(hours: i)),
        temperature: 16 - i.toDouble(),
        summary: i > 2 ? 'Rain showers' : 'Sunny',
        rain: 20 + i * 10,
        wind: 18 + i.toDouble(),
      ),
    ),
    days: List.generate(
      7,
      (i) => DayForecast(
        label: i == 0 ? 'Today' : 'Day $i',
        date: today.add(Duration(days: i)).toIso8601String().substring(0, 10),
        summary: i % 2 == 0 ? 'Partly cloudy' : 'Rain showers',
        high: 17 + i.toDouble(),
        low: 6 + i.toDouble(),
        rain: 30 + i * 5,
        windMax: 24 + i.toDouble(),
      ),
    ),
  );
  final store = MemoryStore();
  store.values[const Settings().cacheKey] = jsonEncode(f.toJson());
  return WeatherController(
    WeatherRepository(
      store,
      WeatherApi(StubTransport((_) async => fixture('canada')), store),
    ),
    publish: (_, _, _) async {},
    schedule: (_) async {},
    locationLookup: locationLookup,
  );
}

class DeferredLocation implements LocationLookup {
  final completion = Completer<Place>();
  @override
  Future<Place> locate({bool requestPermission = true}) => completion.future;
  @override
  Future<void> openSettings(LocationIssue issue) async {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  tzdata.initializeTimeZones();
  setUpAll(loadFonts);
  void viewport(WidgetTester tester, Size size, {double cutout = 0}) {
    tester.view.devicePixelRatio = 2;
    tester.view.physicalSize = size * 2;
    tester.view.viewPadding = FakeViewPadding(top: 48, bottom: cutout * 2);
    tester.view.padding = FakeViewPadding(top: 48, bottom: cutout * 2);
    addTearDown(tester.view.resetPadding);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetViewPadding);
  }

  for (final size in [
    const Size(402, 406),
    const Size(360, 360),
    const Size(320, 320),
    const Size(480, 360),
  ]) {
    testWidgets(
      'compact cards fit $size with camera insets and flip without overflow',
      (tester) async {
        viewport(tester, size, cutout: 72);
        final c = compactController();
        await tester.pumpWidget(DaybreakApp(controller: c));
        await tester.pumpAndSettle();
        expect(find.byType(CompactWeatherView), findsOneWidget);
        expect(find.text('16°'), findsWidgets);
        expect(tester.takeException(), isNull);
        await tester.tap(find.byKey(const ValueKey('face-rain')));
        await tester.pumpAndSettle();
        expect(find.text('Humidity'), findsOneWidget);
        expect(find.text('21 km/h'), findsOneWidget);
        expect(find.text('Mainly sunny'), findsNothing);
        expect(tester.takeException(), isNull);
        await tester.scrollUntilVisible(
          find.byType(HourlyForecastStrip),
          100,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();
        final strip = find.byType(HourlyForecastStrip);
        expect(
          find.descendant(of: strip, matching: find.byType(WeatherChart)),
          findsNothing,
        );
        final list = find.descendant(
          of: strip,
          matching: find.byType(SingleChildScrollView),
        );
        expect(
          tester.widget<SingleChildScrollView>(list).scrollDirection,
          Axis.horizontal,
        );
        await tester.drag(list, const Offset(-600, 0));
        await tester.pumpAndSettle();
        expect(
          find.descendant(of: strip, matching: find.text('9°')),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);
        await tester.scrollUntilVisible(
          find.byKey(const ValueKey('forecast-day-0')),
          100,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();
        final row = find.byKey(const ValueKey('forecast-day-0'));
        expect(tester.getSize(row).height, lessThanOrEqualTo(44));
        expect(
          find.descendant(of: row, matching: find.text('17°')),
          findsOneWidget,
        );
        expect(
          find.descendant(of: row, matching: find.text('6°')),
          findsOneWidget,
        );
        expect(
          find.descendant(
            of: find.byType(DailyForecastList),
            matching: find.byType(WeatherChart),
          ),
          findsNothing,
        );
        expect(tester.takeException(), isNull);
        await tester.scrollUntilVisible(
          find.byKey(const ValueKey('face-rain')),
          -100,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();
        expect(
          find.text('Humidity'),
          findsOneWidget,
        ); // independent state survives vertical scrolling
        await tester.pumpWidget(const SizedBox());
        c.dispose();
      },
    );
  }
  testWidgets(
    'cover puts temperature, rain chance and face controls above the camera inset',
    (tester) async {
      viewport(tester, const Size(402, 406), cutout: 80);
      final c = compactController();
      await tester.pumpWidget(DaybreakApp(controller: c));
      await tester.pumpAndSettle();
      final rain = tester.getRect(find.text('Next hour · 20% rain chance'));
      expect(rain.top, greaterThanOrEqualTo(24));
      expect(rain.bottom, lessThanOrEqualTo(326));
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      c.dispose();
    },
  );
  testWidgets(
    'larger cover text, settings and city search remain scrollable with keyboard',
    (tester) async {
      viewport(tester, const Size(360, 360));
      final c = compactController();
      tester.platformDispatcher.textScaleFactorTestValue = 1.5;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await tester.pumpWidget(DaybreakApp(controller: c));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('face-rain')));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await tester.tap(find.byTooltip('Weather settings'));
      await tester.pumpAndSettle();
      expect(find.byType(SettingsSheet), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.tapAt(const Offset(5, 5));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Toronto'));
      await tester.pumpAndSettle();
      tester.view.viewInsets = const FakeViewPadding(bottom: 360);
      addTearDown(tester.view.resetViewInsets);
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('city-search-scroll')), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      c.dispose();
    },
  );
  testWidgets('opening the phone changes layout and keeps weather and units', (
    tester,
  ) async {
    viewport(tester, const Size(402, 406));
    final c = compactController();
    await tester.pumpWidget(DaybreakApp(controller: c));
    await tester.pumpAndSettle();
    await c.update(c.settings.copyWith(fahrenheit: true));
    await tester.pumpAndSettle();
    expect(find.byType(CompactWeatherView), findsOneWidget);
    expect(find.text('61°'), findsWidgets);
    tester.view.physicalSize = const Size(780, 1688);
    await tester.pumpAndSettle();
    expect(find.byType(CompactWeatherView), findsNothing);
    expect(find.text('Toronto'), findsOneWidget);
    expect(find.text('61°'), findsWidgets);
    expect(tester.takeException(), isNull);
    tester.view.physicalSize = const Size(804, 812);
    await tester.pumpAndSettle();
    expect(find.byType(CompactWeatherView), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    c.dispose();
  });
  testWidgets(
    'reduced motion flips immediately and exposes only the visible face',
    (tester) async {
      viewport(tester, const Size(402, 406));
      final c = compactController();
      tester.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(disableAnimations: true);
      addTearDown(
        tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
      );
      await tester.pumpWidget(DaybreakApp(controller: c));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('face-rain')));
      await tester.pump();
      expect(find.text('Humidity'), findsOneWidget);
      expect(find.text('Mainly sunny'), findsNothing);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      c.dispose();
    },
  );
  testWidgets(
    'dismissing the picker while locating does not pop a disposed route',
    (tester) async {
      viewport(tester, const Size(402, 406));
      final location = DeferredLocation();
      final c = compactController(locationLookup: location);
      await tester.pumpWidget(DaybreakApp(controller: c));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Toronto'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Use current location'));
      await tester.pump();
      Navigator.of(tester.element(find.byType(PlaceSheet))).pop();
      await tester.pumpAndSettle();
      location.completion.complete(
        const Place(
          name: 'GPS fix',
          latitude: 43.66,
          longitude: -79.4,
          country: 'CA',
          timezone: 'America/Toronto',
          canadaSite: 'on-143',
          isCurrentLocation: true,
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(c.settings.place.isCurrentLocation, isTrue);
      await tester.pumpWidget(const SizedBox());
      c.dispose();
    },
  );

  testWidgets(
    'Razr 2025 selects an hour above the camera and keeps it when opened',
    (tester) async {
      const density = 420 / 160;
      const camera = 84.0;
      const status = 24.0;
      tester.view.devicePixelRatio = density;
      tester.view.physicalSize = const Size(1056, 1066);
      tester.view.viewPadding =
          tester.view.padding = const FakeViewPadding(
            top: status * density,
            bottom: camera * density,
          );
      addTearDown(tester.view.resetPadding);
      addTearDown(tester.view.resetViewPadding);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final c = compactController();
      await tester.pumpWidget(DaybreakApp(controller: c));
      await tester.pumpAndSettle();
      void aboveCamera(Finder finder) {
        final bounds = tester.getRect(finder);
        expect(bounds.top, greaterThanOrEqualTo(status));
        expect(bounds.bottom, lessThanOrEqualTo(1066 / density - camera));
      }

      expect(
        SystemChrome.latestStyle?.statusBarIconBrightness,
        Brightness.light,
      );
      final bars = SystemChrome.latestStyle!;
      expect(bars.systemNavigationBarIconBrightness, Brightness.dark);
      expect(bars.systemNavigationBarContrastEnforced, isTrue);
      expect(
        bars.systemNavigationBarColor!.computeLuminance(),
        greaterThan(.5),
      );
      aboveCamera(find.text('Next hour · 20% rain chance'));
      for (final button in [
        find.byTooltip('Refresh forecast'),
        find.byTooltip('Weather settings'),
        find.byKey(const ValueKey('face-rain')),
        find.byKey(const ValueKey('face-temperature')),
      ]) {
        aboveCamera(button);
        expect(tester.getSize(button).height, greaterThanOrEqualTo(48));
      }
      final hour = c.forecast!.hours[2];
      final cell = find.byKey(
        ValueKey('hour-pip-${hour.time.toIso8601String()}'),
      );
      await tester.ensureVisible(cell);
      await tester.pumpAndSettle();
      await tester.tap(cell);
      await tester.pumpAndSettle();
      aboveCamera(find.text('Now'));
      aboveCamera(find.text('40% rain chance'));
      tester.view.physicalSize = const Size(1080, 2640);
      tester.view.viewPadding =
          tester.view.padding = const FakeViewPadding(top: 100, bottom: 60);
      await tester.pumpAndSettle();
      expect(find.byType(CompactWeatherView), findsNothing);
      expect(
        SystemChrome.latestStyle?.statusBarIconBrightness,
        Brightness.dark,
      );
      expect(find.text('40% rain chance'), findsOneWidget);
      await tester.tap(find.text('Now'));
      await tester.pumpAndSettle();
      expect(find.text('Next hour · 20% rain chance'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      c.dispose();
    },
  );

  testWidgets('cover keyboard leaves a visible line for city search', (
    tester,
  ) async {
    viewport(tester, const Size(402, 406));
    final c = compactController();
    await tester.pumpWidget(DaybreakApp(controller: c));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Toronto'));
    await tester.pumpAndSettle();
    final input = find.byType(TextField);
    await tester.tap(input);
    await tester.pumpAndSettle();
    // The Android 15 keyboard with suggestions left 44 dp below the status bar.
    tester.view.viewInsets = const FakeViewPadding(bottom: 338 * 2);
    addTearDown(tester.view.resetViewInsets);
    await tester.pumpAndSettle();
    tester.testTextInput.enterText('V');
    await tester.pumpAndSettle();
    final field = tester.getRect(input);
    expect(field.top, greaterThanOrEqualTo(24));
    expect(field.bottom, lessThanOrEqualTo(68));
    final text = tester.getRect(find.byType(EditableText));
    expect(text.top, greaterThanOrEqualTo(24));
    expect(text.bottom, lessThanOrEqualTo(68));
    expect(text.height, greaterThan(12));
    expect(tester.widget<TextField>(input).controller!.text, 'V');
    tester.view.resetViewInsets();
    await tester.pumpAndSettle();
    expect(find.text('Vancouver'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    c.dispose();
  });

  testWidgets(
    'large text reflows the forecast and keeps search usable across a fold',
    (tester) async {
      viewport(tester, const Size(320, 320), cutout: 72);
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final c = compactController();
      await tester.pumpWidget(DaybreakApp(controller: c));
      await tester.pumpAndSettle();
      final rain = find.byKey(const ValueKey('face-rain'));
      await tester.ensureVisible(rain);
      await tester.pumpAndSettle();
      await tester.tap(rain);
      await tester.pumpAndSettle();
      expect(find.text('Humidity'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.tap(find.text('Toronto'));
      await tester.pumpAndSettle();
      final input = find.byType(TextField);
      await tester.ensureVisible(input);
      await tester.enterText(input, 'V');
      tester.view.viewInsets = const FakeViewPadding(bottom: 320);
      addTearDown(tester.view.resetViewInsets);
      await tester.pumpAndSettle();
      tester.view.physicalSize = const Size(822, 2012);
      await tester.pumpAndSettle();
      expect(tester.widget<TextField>(input).controller!.text, 'V');
      expect(find.byType(PlaceSheet), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      c.dispose();
    },
  );

  testWidgets('cover-card previews', (tester) async {
    viewport(tester, const Size(402, 406), cutout: 48);
    final c = compactController();
    final key = GlobalKey();
    await tester.pumpWidget(
      RepaintBoundary(key: key, child: DaybreakApp(controller: c)),
    );
    await tester.pumpAndSettle();
    Future<void> save(String name) async {
      await tester.runAsync(() async {
        final render =
            key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
        final image = await render.toImage(pixelRatio: 2);
        final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
        final f = File('build/previews/$name.png');
        await f.parent.create(recursive: true);
        await f.writeAsBytes(bytes!.buffer.asUint8List());
        image.dispose();
      });
    }

    await save('cover-front');
    await tester.tap(find.byKey(const ValueKey('face-rain')));
    await tester.pumpAndSettle();
    await save('cover-back');
    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('forecast-day-0')),
      100,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    await save('cover-days');
    await tester.pumpWidget(const SizedBox());
    c.dispose();
  });
}
