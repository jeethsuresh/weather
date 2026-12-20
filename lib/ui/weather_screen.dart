import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:home_widget/home_widget.dart';
import 'interaction_juice.dart';
import '../background.dart';
import 'package:intl/intl.dart';

import '../controller.dart';
import '../gravitas_navigation.dart';
import '../models.dart';
import '../location.dart';

import '../sky.dart';
import 'sky_weather.dart';
import 'compact_weather.dart';
import 'weather_style.dart';
import 'forecast_cards.dart';
import 'forecast_explorer.dart';
import 'forecast_feedback.dart';
import 'forecast_status.dart';
import 'forecast_chart_data.dart';
import '../release_details.dart';

class WeatherScreen extends StatefulWidget {
  const WeatherScreen({super.key, required this.controller});
  final WeatherController controller;

  @override
  State<WeatherScreen> createState() => _WeatherScreenState();
}

class _WeatherScreenState extends State<WeatherScreen> {
  WeatherController get controller => widget.controller;
  late final Timer skyTimer;
  final hourSelection = ForecastSelectionController();
  @override
  void initState() {
    super.initState();
    skyTimer = Timer.periodic(const Duration(minutes: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    skyTimer.cancel();
    hourSelection.dispose();
    super.dispose();
  }

  bool get desktop => switch (defaultTargetPlatform) {
    TargetPlatform.macOS ||
    TargetPlatform.windows ||
    TargetPlatform.linux => true,
    _ => false,
  };

  void _places(BuildContext context) => _showPanel(
    context,
    'Cities',
    PlaceSheet(controller: controller, desktop: desktop),
  );
  void _settings(BuildContext context) => _showPanel(
    context,
    'Weather settings',
    SettingsSheet(controller: controller, desktop: desktop),
  );

  void _showPanel(BuildContext context, String title, Widget panel) {
    if (ModalRoute.of(context)?.isCurrent != true) return;
    if (desktop) {
      showDialog<void>(
        context: context,
        builder:
            (dialog) => Dialog(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 520),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 8, 8, 4),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              title,
                              style: Theme.of(dialog).textTheme.titleLarge,
                            ),
                          ),
                          IconButton(
                            tooltip: 'Close',
                            onPressed: () => Navigator.pop(dialog),
                            icon: const Icon(Icons.close),
                          ),
                        ],
                      ),
                    ),
                    Flexible(child: panel),
                  ],
                ),
              ),
            ),
      );
    } else {
      showModalBottomSheet<void>(
        routeSettings: RouteSettings(
          arguments: HistoryDestination(
            () => _showPanel(context, title, panel),
          ),
        ),
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        showDragHandle: true,
        builder: (_) => panel,
      );
    }
  }

  Widget _desktopControls(BuildContext context, Widget child) {
    if (!desktop) return child;
    void refresh() {
      if (ModalRoute.of(context)?.isCurrent == true && !controller.loading) {
        unawaited(controller.refresh(force: true));
      }
    }

    if (defaultTargetPlatform == TargetPlatform.macOS) {
      return PlatformMenuBar(
        menus: [
          PlatformMenu(
            label: 'Daybreak',
            menus: [
              const PlatformProvidedMenuItem(
                type: PlatformProvidedMenuItemType.about,
              ),
              PlatformMenuItem(
                label: 'Settings…',
                shortcut: const SingleActivator(
                  LogicalKeyboardKey.comma,
                  meta: true,
                ),
                onSelected: () => _settings(context),
              ),
              const PlatformMenuItemGroup(
                members: [
                  PlatformProvidedMenuItem(
                    type: PlatformProvidedMenuItemType.servicesSubmenu,
                  ),
                  PlatformProvidedMenuItem(
                    type: PlatformProvidedMenuItemType.hide,
                  ),
                  PlatformProvidedMenuItem(
                    type: PlatformProvidedMenuItemType.hideOtherApplications,
                  ),
                  PlatformProvidedMenuItem(
                    type: PlatformProvidedMenuItemType.showAllApplications,
                  ),
                  PlatformProvidedMenuItem(
                    type: PlatformProvidedMenuItemType.quit,
                  ),
                ],
              ),
            ],
          ),
          PlatformMenu(
            label: 'Forecast',
            menus: [
              PlatformMenuItem(
                label: 'Choose city…',
                shortcut: const SingleActivator(
                  LogicalKeyboardKey.keyL,
                  meta: true,
                ),
                onSelected: () => _places(context),
              ),
              PlatformMenuItem(
                label: 'Refresh forecast',
                shortcut: const SingleActivator(
                  LogicalKeyboardKey.keyR,
                  meta: true,
                ),
                onSelected: refresh,
              ),
            ],
          ),
          const PlatformMenu(
            label: 'Window',
            menus: [
              PlatformProvidedMenuItem(
                type: PlatformProvidedMenuItemType.minimizeWindow,
              ),
              PlatformProvidedMenuItem(
                type: PlatformProvidedMenuItemType.zoomWindow,
              ),
              PlatformProvidedMenuItem(
                type: PlatformProvidedMenuItemType.toggleFullScreen,
              ),
            ],
          ),
        ],
        child: child,
      );
    }
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.f5): refresh,
        const SingleActivator(LogicalKeyboardKey.keyL, control: true):
            () => _places(context),
        const SingleActivator(LogicalKeyboardKey.comma, control: true):
            () => _settings(context),
      },
      child: Focus(autofocus: true, child: child),
    );
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([controller, hourSelection]),
    builder:
        (context, _) => HistoryBoundary(
          key: ValueKey(controller.initialized),
          value: (
            place: controller.settings.place,
            hour: hourSelection.snapshot,
          ),
          sameDestination:
              (a, b) =>
                  (a.place.isCurrentLocation && b.place.isCurrentLocation) ||
                  (a.place.id == b.place.id &&
                      a.place.isCurrentLocation == b.place.isCurrentLocation),
          restore: (destination) {
            hourSelection.restore(destination.hour);
            unawaited(controller.selectPlace(destination.place));
          },
          child: Builder(
            builder: (context) {
              final s = controller.settings;
              final f = controller.forecast;
              final now = controller.repository.api.now();
              final hours =
                  f == null ? <HourForecast>[] : upcomingChartHours(f, now);
              final scale =
                  MediaQuery.textScalerOf(
                    context,
                  ).scale(1).clamp(1, 2.5).toDouble();
              if (useCompactWeatherLayout(MediaQuery.sizeOf(context))) {
                return WarningEdges(
                  hazards: warningEdges(f?.alerts ?? [], now),
                  child: CompactWeatherView(
                    selection: hourSelection,
                    controller: controller,
                    onPlaces: () => _places(context),
                    onSettings: () => _settings(context),
                  ),
                );
              }
              return _desktopControls(
                context,
                WarningEdges(
                  hazards: warningEdges(f?.alerts ?? [], now),
                  child: Scaffold(
                    backgroundColor: SkyPalette.at(s, f, now).background,
                    body: SafeArea(
                      bottom: false,
                      child: Center(
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 860),
                          child: RefreshIndicator(
                            onRefresh: () => controller.refresh(force: true),
                            color: ink,
                            child: CustomScrollView(
                              key: PageStorageKey(
                                'forecast-scroll-${s.place.id}',
                              ),
                              physics: const AlwaysScrollableScrollPhysics(),
                              slivers: [
                                SliverPadding(
                                  padding: const EdgeInsets.fromLTRB(
                                    24,
                                    18,
                                    16,
                                    12,
                                  ),
                                  sliver: SliverToBoxAdapter(
                                    child: Row(
                                      children: [
                                        Container(
                                          width: 28,
                                          height: 28,
                                          decoration: const BoxDecoration(
                                            color: ink,
                                            shape: BoxShape.circle,
                                          ),
                                          child: const Icon(
                                            Icons.wb_sunny_outlined,
                                            color: Color(0xffffd8a5),
                                            size: 18,
                                          ),
                                        ),
                                        const SizedBox(width: 9),
                                        const Expanded(
                                          child: Text(
                                            'DAYBREAK',
                                            style: TextStyle(
                                              fontSize: 12,
                                              fontWeight: FontWeight.w700,
                                              letterSpacing: 3,
                                            ),
                                          ),
                                        ),
                                        if (controller.loading)
                                          const Padding(
                                            padding: EdgeInsets.all(14),
                                            child: SizedBox(
                                              width: 19,
                                              height: 19,
                                              child: CircularProgressIndicator(
                                                strokeWidth: 2,
                                              ),
                                            ),
                                          )
                                        else
                                          WeatherActionButton(
                                            tooltip: 'Refresh forecast',
                                            onPressed:
                                                () => controller.refresh(
                                                  force: true,
                                                ),
                                            icon: const Icon(
                                              Icons.refresh,
                                              size: 22,
                                            ),
                                          ),
                                        WeatherActionButton(
                                          tooltip: 'Weather settings',
                                          onPressed: () => _settings(context),
                                          icon: const Icon(
                                            Icons.tune,
                                            size: 22,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                                SliverPadding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 24,
                                  ),
                                  sliver: SliverToBoxAdapter(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        InkWell(
                                          borderRadius: BorderRadius.circular(
                                            14,
                                          ),
                                          onTap: () => _places(context),
                                          child: Padding(
                                            padding: const EdgeInsets.symmetric(
                                              vertical: 10,
                                            ),
                                            child: Row(
                                              children: [
                                                const Icon(
                                                  Icons.location_on_outlined,
                                                  size: 23,
                                                ),
                                                const SizedBox(width: 7),
                                                Flexible(
                                                  child: Text(
                                                    s.place.name,
                                                    style: const TextStyle(
                                                      fontSize: 29,
                                                      fontWeight:
                                                          FontWeight.w600,
                                                      letterSpacing: -.8,
                                                    ),
                                                  ),
                                                ),
                                                const SizedBox(width: 8),
                                                const Icon(
                                                  Icons.expand_more,
                                                  size: 23,
                                                ),
                                              ],
                                            ),
                                          ),
                                        ),
                                        Text(
                                          [
                                            if (s.place.subtitle.isNotEmpty)
                                              s.place.subtitle,
                                            DateFormat(
                                              'EEE, MMM d',
                                            ).format(s.place.local(now)),
                                          ].join(' · '),
                                          style: const TextStyle(
                                            color: muted,
                                            fontSize: 13,
                                          ),
                                        ),
                                        if (f != null)
                                          Text(
                                            f.source.label,
                                            style: const TextStyle(
                                              color: ink,
                                              fontSize: 13,
                                              fontWeight: FontWeight.w600,
                                            ),
                                          ),
                                        const SizedBox(height: 6),
                                        OfficialAlerts(
                                          forecast: f,
                                          place: s.place,
                                          now: now,
                                          loading: controller.loading,
                                        ),
                                        if (f == null)
                                          _EmptyForecast(
                                            controller: controller,
                                            onChoosePlace:
                                                () => _places(context),
                                          )
                                        else ...[
                                          ForecastRefreshFeedback(
                                            key: ValueKey(
                                              'card-current-${s.place.id}',
                                            ),
                                            forecast: f,
                                            child: CurrentWeatherCard(
                                              selection: hourSelection,
                                              forecast: f,
                                              settings: s,
                                              now: now,
                                              height: 310 * scale,
                                            ),
                                          ),
                                          SkyDetails(
                                            settings: s,
                                            forecast: f,
                                            now: now,
                                          ),
                                          if (controller.error
                                              case final error?)
                                            _Notice(
                                              error,
                                              icon: Icons.cloud_off_outlined,
                                            ),
                                          if (f.notice != null)
                                            _Notice(
                                              f.notice!,
                                              icon: Icons.info_outline,
                                            ),
                                          if (controller.backgroundError !=
                                              null)
                                            _Notice(
                                              controller.backgroundError!,
                                              icon: Icons.schedule,
                                            ),
                                          const SizedBox(height: 6),
                                          _SectionTitle(
                                            'Hourly forecast',
                                            trailing: 'NEXT 24 HOURS',
                                          ),
                                          const SizedBox(height: 8),
                                          if (hours.isEmpty)
                                            const _Card(
                                              child: Padding(
                                                padding: EdgeInsets.all(22),
                                                child: Text(
                                                  'Your saved hourly forecast has ended. Refresh when you’re online.',
                                                ),
                                              ),
                                            )
                                          else
                                            ForecastExplorer(
                                              selection: hourSelection,
                                              key: ValueKey(
                                                'card-hours-${s.place.id}',
                                              ),
                                              forecast: f,
                                              now: now,
                                              settings: s,
                                            ),
                                          const SizedBox(height: 16),
                                          const _SectionTitle(
                                            'Daily forecast',
                                            trailing: 'HIGH / LOW',
                                          ),
                                          const SizedBox(height: 8),
                                          DailyForecastList(
                                            key: ValueKey(
                                              'forecast-days-${s.place.id}',
                                            ),
                                            forecast: f,
                                            settings: s,
                                            now: now,
                                          ),
                                          const SizedBox(height: 16),
                                          const _SectionTitle(
                                            'Outside, in detail',
                                          ),
                                          const SizedBox(height: 14),
                                          LayoutBuilder(
                                            builder: (context, constraints) {
                                              final tiles = [
                                                _Metric(
                                                  icon:
                                                      Icons.thermostat_outlined,
                                                  label: 'FEELS LIKE',
                                                  value: s.temperature(
                                                    f.feelsLike,
                                                  ),
                                                  detail:
                                                      f.feelsLike == null
                                                          ? 'Not reported by source'
                                                          : 'Apparent temperature',
                                                ),
                                                _Metric(
                                                  icon: Icons.air,
                                                  label: 'WIND',
                                                  value: s.wind(f.wind),
                                                  detail: 'Near the surface',
                                                ),
                                                _Metric(
                                                  icon:
                                                      Icons.water_drop_outlined,
                                                  label: 'HUMIDITY',
                                                  value:
                                                      f.humidity == null
                                                          ? '—'
                                                          : '${f.humidity!.round()}%',
                                                  detail: 'Relative humidity',
                                                ),
                                                _Metric(
                                                  icon: Icons.umbrella_outlined,
                                                  label: 'PRECIPITATION',
                                                  value: probability(
                                                    f.nextHourRain(now),
                                                  ),
                                                  detail:
                                                      'Chance in the next hour',
                                                ),
                                              ];
                                              return Wrap(
                                                spacing: 12,
                                                runSpacing: 12,
                                                children:
                                                    tiles
                                                        .map(
                                                          (t) => SizedBox(
                                                            width:
                                                                (constraints
                                                                        .maxWidth -
                                                                    12) /
                                                                2,
                                                            child: t,
                                                          ),
                                                        )
                                                        .toList(),
                                              );
                                            },
                                          ),
                                          const SizedBox(height: 24),
                                          _SourceCard(
                                            forecast: f,
                                            onTap: () => _settings(context),
                                          ),
                                        ],
                                        const SizedBox(height: 24),
                                        Center(
                                          child: Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              const Icon(
                                                Icons.phonelink_lock_outlined,
                                                size: 14,
                                                color: muted,
                                              ),
                                              const SizedBox(width: 7),
                                              Flexible(
                                                child: Text(
                                                  s.hourly
                                                      ? 'Stored on this device · hourly checks'
                                                      : 'Stored on this device · manual updates',
                                                  style: const TextStyle(
                                                    fontSize: 11,
                                                    color: muted,
                                                  ),
                                                  textAlign: TextAlign.center,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                        const SizedBox(height: 36),
                                      ],
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        ),
  );
}

class _Metric extends StatelessWidget {
  const _Metric({
    required this.icon,
    required this.label,
    required this.value,
    required this.detail,
  });
  final IconData icon;
  final String label, value, detail;
  @override
  Widget build(BuildContext context) => _Card(
    child: Padding(
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 21, color: muted),
          const SizedBox(height: 18),
          Text(
            label,
            style: const TextStyle(
              fontSize: 9,
              color: muted,
              letterSpacing: 1,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 7),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              value,
              style: const TextStyle(
                fontSize: 25,
                fontWeight: FontWeight.w500,
                letterSpacing: -.6,
              ),
            ),
          ),
          const SizedBox(height: 7),
          Text(detail, style: const TextStyle(fontSize: 10, color: muted)),
        ],
      ),
    ),
  );
}

class _SourceCard extends StatelessWidget {
  const _SourceCard({required this.forecast, required this.onTap});
  final Forecast forecast;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => InkWell(
    onTap: onTap,
    borderRadius: BorderRadius.circular(22),
    child: Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: mint,
        borderRadius: BorderRadius.circular(22),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.public, size: 22, color: Color(0xff416c8d)),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  forecast.source.label,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 5),
                Text(
                  forecast.station == null
                      ? 'Weather source settings'
                      : 'Forecast station · ${forecast.station}',
                  style: const TextStyle(fontSize: 11, color: muted),
                ),
                if (forecast.source == WeatherSource.openMeteo)
                  const Padding(
                    padding: EdgeInsets.only(top: 5),
                    child: Text(
                      'Open-Meteo · CC BY 4.0',
                      style: TextStyle(fontSize: 10, color: muted),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          const Icon(Icons.arrow_outward, size: 16, color: muted),
        ],
      ),
    ),
  );
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.title, {this.trailing});
  final String title;
  final String? trailing;
  @override
  Widget build(BuildContext context) => Row(
    children: [
      Expanded(
        child: Text(
          title,
          style: const TextStyle(
            fontSize: 17,
            fontWeight: FontWeight.w600,
            letterSpacing: -.3,
          ),
        ),
      ),
      if (trailing != null)
        Text(
          trailing!,
          style: const TextStyle(fontSize: 9, color: muted, letterSpacing: .6),
        ),
    ],
  );
}

class _Card extends StatelessWidget {
  const _Card({required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(22),
      border: Border.all(color: const Color(0xffdce7f0)),
    ),
    child: child,
  );
}

class _Notice extends StatelessWidget {
  const _Notice(this.text, {required this.icon});
  final String text;
  final IconData icon;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: Container(
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: const Color(0xffffefd9),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 18, color: const Color(0xff8a6236)),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              text,
              style: const TextStyle(fontSize: 12, color: Color(0xff775a35)),
            ),
          ),
        ],
      ),
    ),
  );
}

class _EmptyForecast extends StatelessWidget {
  const _EmptyForecast({required this.controller, required this.onChoosePlace});
  final WeatherController controller;
  final VoidCallback onChoosePlace;
  @override
  Widget build(BuildContext context) => _Card(
    child: Padding(
      padding: const EdgeInsets.all(28),
      child: Column(
        children: [
          const Icon(Icons.wb_sunny_outlined, size: 65, color: orange),
          const SizedBox(height: 24),
          Text(
            controller.loading ? 'Loading forecast' : 'Forecast unavailable',
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w500),
          ),
          const SizedBox(height: 14),
          Text(
            controller.error ??
                'Getting the forecast for ${controller.settings.place.name}…',
            textAlign: TextAlign.center,
            style: const TextStyle(color: muted, fontSize: 13, height: 1.5),
          ),
          const SizedBox(height: 24),
          FilledButton(
            onPressed:
                controller.loading
                    ? null
                    : () => controller.refresh(force: true),
            child: const Text('Try again'),
          ),
          TextButton(
            onPressed: onChoosePlace,
            child: const Text('Choose a different city'),
          ),
        ],
      ),
    ),
  );
}

class PlaceSheet extends StatefulWidget {
  const PlaceSheet({super.key, required this.controller, this.desktop = false});
  final bool desktop;
  final WeatherController controller;
  @override
  State<PlaceSheet> createState() => _PlaceSheetState();
}

class _PlaceSheetState extends State<PlaceSheet> {
  final input = TextEditingController();
  Timer? debounce;
  int generation = 0;
  List<Place> results = [];
  bool searching = false;
  String? error;
  static const suggested = [
    Place.toronto,
    Place(
      name: 'Vancouver',
      latitude: 49.2827,
      longitude: -123.1207,
      country: 'CA',
      timezone: 'America/Vancouver',
      region: 'British Columbia',
    ),
    Place(
      name: 'Montréal',
      latitude: 45.5017,
      longitude: -73.5673,
      country: 'CA',
      timezone: 'America/Toronto',
      region: 'Quebec',
    ),
    Place(
      name: 'New York',
      latitude: 40.7128,
      longitude: -74.006,
      country: 'US',
      timezone: 'America/New_York',
      region: 'New York',
    ),
  ];
  void search(String query) {
    debounce?.cancel();
    final token = ++generation;
    if (query.trim().length < 2) {
      setState(() {
        results = [];
        searching = false;
        error = null;
      });
      return;
    }
    setState(() {
      searching = true;
      results = [];
      error = null;
    });
    debounce = Timer(const Duration(milliseconds: 400), () async {
      try {
        final found = await widget.controller.repository.api.search(query);
        if (!mounted || token != generation) return;
        setState(() {
          results = found;
          searching = false;
        });
      } catch (_) {
        if (!mounted || token != generation) return;
        setState(() {
          error =
              'Online search is unavailable. Recent cities are available offline.';
          searching = false;
        });
      }
    });
  }

  @override
  void dispose() {
    debounce?.cancel();
    input.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final current = widget.controller.settings;
    final query = input.text.trim().toLowerCase();
    final recent =
        {
              if (!current.place.isCurrentLocation)
                current.place.id: current.place,
              for (final place in current.recentPlaces) place.id: place,
            }.values
            .where(
              (place) =>
                  query.length < 2 ||
                  '${place.name} ${place.subtitle}'.toLowerCase().contains(
                    query,
                  ),
            )
            .toList();
    final savedIds = recent.map((place) => place.id).toSet();
    final places =
        (query.length < 2 ? suggested : results)
            .where((place) => !savedIds.contains(place.id))
            .toList();

    void choose(Place place) {
      Navigator.pop(context);
      unawaited(widget.controller.selectPlace(place));
    }

    final media = MediaQuery.of(context);
    final available = math.max(
      0.0,
      media.size.height - media.viewInsets.bottom - media.padding.top - 44,
    );
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 0, 20, media.viewInsets.bottom),
      child: SizedBox(
        height: math.min(520.0, available),
        child: ListView(
          key: const ValueKey('city-search-scroll'),
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          padding: const EdgeInsets.only(bottom: 20),
          children: [
            if (!widget.desktop)
              const Text(
                'Choose a city',
                style: TextStyle(fontSize: 23, fontWeight: FontWeight.w600),
              ),
            _LocationChoice(
              controller: widget.controller,
              onSelected: () => Navigator.pop(context),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: input,
              onChanged: search,
              autofocus: widget.desktop,
              textInputAction: TextInputAction.search,
              onSubmitted: (_) {
                final matches = [...recent, ...places];
                if (query.length >= 2 && matches.length == 1) {
                  choose(matches.single);
                }
              },
              decoration: InputDecoration(
                hintText: 'Search a city or postal code',
                prefixIcon: const Icon(Icons.search),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
                suffixIcon:
                    searching
                        ? const Padding(
                          padding: EdgeInsets.all(15),
                          child: SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          ),
                        )
                        : null,
              ),
            ),
            const SizedBox(height: 10),
            if (error != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(
                  error!,
                  style: const TextStyle(color: muted, fontSize: 12),
                ),
              ),
            if (places.isEmpty && recent.isEmpty && !searching && error == null)
              const Padding(
                padding: EdgeInsets.all(20),
                child: Text('No cities found. Try a nearby larger city.'),
              ),
            for (final (label, cities) in [
              ('Recent cities', recent),
              (
                query.length < 2 ? 'Suggested cities' : 'Search results',
                places,
              ),
            ])
              if (cities.isNotEmpty) ...[
                Text(
                  label,
                  style: const TextStyle(
                    fontSize: 12,
                    color: muted,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                for (final place in cities)
                  ListTile(
                    key: ValueKey('city-${place.id}'),
                    selected: place.id == widget.controller.settings.place.id,
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.location_city_outlined),
                    title: Text(place.name),
                    subtitle: Text(place.subtitle),
                    trailing:
                        place.id == widget.controller.settings.place.id
                            ? const Icon(
                              Icons.check_circle_outline,
                              semanticLabel: 'Current city',
                            )
                            : const Icon(Icons.north_east, size: 18),
                    onTap: () => choose(place),
                  ),
              ],
            const Text(
              'City search by Open-Meteo / GeoNames',
              style: TextStyle(fontSize: 10, color: muted),
            ),
          ],
        ),
      ),
    );
  }
}

class SettingsSheet extends StatelessWidget {
  const SettingsSheet({
    super.key,
    required this.controller,
    this.desktop = false,
  });
  final bool desktop;
  final WeatherController controller;
  Future<void> addWidget(BuildContext context, String provider) async {
    try {
      if (await HomeWidget.isRequestPinWidgetSupported() != true) {
        throw UnsupportedError('Launcher pinning unavailable');
      }
      await HomeWidget.requestPinWidget(androidName: provider);
    } catch (_) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Long-press your home screen, choose Widgets, then Daybreak.',
            ),
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: controller,
    builder: (context, _) {
      final s = controller.settings;
      Widget options([ScrollController? scrollController]) => ListView(
        controller: scrollController,
        shrinkWrap: desktop,
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 30),
        children: [
          if (!desktop)
            const Text(
              'Weather settings',
              style: TextStyle(fontSize: 24, fontWeight: FontWeight.w600),
            ),
          _LocationChoice(controller: controller),
          const SizedBox(height: 12),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Fahrenheit'),
            subtitle: const Text(
              'Temperature in °F · wind in mph',
              style: TextStyle(fontSize: 12),
            ),
            value: s.fahrenheit,
            onChanged: (v) => controller.update(s.copyWith(fahrenheit: v)),
          ),
          if (androidWeatherWidgets || iosWeatherWidgets)
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Hourly background checks'),
              subtitle: Text(
                iosWeatherWidgets
                    ? 'iOS chooses when checks run. Opening the app catches up.'
                    : 'Android may delay checks to save battery. Opening the app catches up.',
                style: const TextStyle(fontSize: 12),
              ),
              value: s.hourly,
              onChanged: (v) => controller.update(s.copyWith(hourly: v)),
            ),
          const Divider(height: 36),
          Text(
            'Weather source for ${s.place.name}',
            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600),
          ),
          if (controller.forecast case final forecast?)
            Text(
              'Using ${forecast.source.label}. ${forecast.notice ?? ''}'.trim(),
              style: const TextStyle(color: muted, fontSize: 12),
            ),
          const SizedBox(height: 8),
          for (final source in WeatherSource.values.where(
            (source) => source.supports(s.place),
          ))
            RadioListTile<WeatherSource>(
              contentPadding: EdgeInsets.zero,
              title: Text(source.label, style: const TextStyle(fontSize: 14)),
              subtitle: Text(
                source.description,
                style: const TextStyle(fontSize: 11),
              ),
              value: source,
              groupValue: s.source,
              onChanged: (value) {
                if (value != null) {
                  unawaited(controller.update(s.copyWith(source: value)));
                }
              },
            ),
          if (androidWeatherWidgets) ...[
            const Divider(height: 36),
            const Text(
              'Home-screen widgets',
              style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 8),
            for (final option in const [
              ('1×1', 'Temperature + icon', 'TemperatureWidgetProvider'),
              ('2×1', 'Temperature, icon + weather', 'SummaryWidgetProvider'),
              ('2×2', 'Weather, wind + precipitation', 'WeatherWidgetProvider'),
            ])
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Container(
                  width: 48,
                  height: 40,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: ink,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    option.$1,
                    style: const TextStyle(color: Colors.white, fontSize: 13),
                  ),
                ),
                title: Text(option.$2, style: const TextStyle(fontSize: 13)),
                trailing: const Icon(Icons.add_circle_outline, size: 22),
                onTap: () => addWidget(context, option.$3),
              ),
          ] else if (iosWeatherWidgets) ...[
            const Divider(height: 36),
            const Text(
              'Home-screen widgets',
              style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 8),
            const Text(
              'Touch and hold the Home Screen, tap Edit, then Add Widget and choose Daybreak.',
              style: TextStyle(color: muted, fontSize: 12),
            ),
          ],
          const SizedBox(height: 24),
          const Text(
            'Data and privacy',
            style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 8),
          Text(
            'No account, ads, analytics, or app server. Settings and forecasts are stored locally. '
            'Forecast coordinates go directly to the selected weather service. City searches and location timezone lookup go to Open-Meteo. '
            'Location is optional and requested only while the app is in use.'
            '${androidWeatherWidgets || iosWeatherWidgets ? ' The saved area is used for background weather checks.' : ''}',
            style: const TextStyle(color: muted, fontSize: 12, height: 1.6),
          ),
          const SizedBox(height: 16),
          const Text(
            'Sources & attribution',
            style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
          ),
          TextButton(
            onPressed:
                () => openWeatherLink(
                  context,
                  'https://eccc-msc.github.io/open-data/',
                ),
            child: const Text('Environment and Climate Change Canada'),
          ),
          TextButton(
            onPressed:
                () => openWeatherLink(
                  context,
                  'https://www.weather.gov/documentation/services-web-api',
                ),
            child: const Text('NOAA / National Weather Service'),
          ),
          TextButton(
            onPressed:
                () => openWeatherLink(context, 'https://open-meteo.com/'),
            child: const Text('Weather data by Open-Meteo · CC BY 4.0'),
          ),
          TextButton(
            onPressed:
                () => openWeatherLink(context, 'https://www.geonames.org/'),
            child: const Text('Location data by GeoNames · CC BY 4.0'),
          ),
          const Text(
            'Open-Meteo’s free endpoint is for non-commercial use. National alerts are shown when supplied by the selected national service; '
            'Open-Meteo does not supply official alerts. Background checks and the widget are not an emergency warning system.',
            style: TextStyle(fontSize: 10, color: muted, height: 1.5),
          ),
          const Divider(height: 36),
          const Text('Version', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
          const SizedBox(height: 8),
          const ReleaseDetails(),
        ],
      );
      if (desktop) return options();
      return DraggableScrollableSheet(
        expand: false,
        initialChildSize: .85,
        maxChildSize: .95,
        minChildSize: .5,
        builder: (_, scrollController) => options(scrollController),
      );
    },
  );
}

class _LocationChoice extends StatelessWidget {
  const _LocationChoice({required this.controller, this.onSelected});
  final WeatherController controller;
  final VoidCallback? onSelected;
  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: controller,
    builder:
        (context, _) => Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading:
                  controller.locating
                      ? const SizedBox(
                        width: 24,
                        height: 24,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                      : const Icon(Icons.my_location),
              title: Text(
                controller.locating
                    ? 'Finding your location…'
                    : 'Use current location',
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                ),
              ),
              subtitle: Text(
                controller.settings.place.isCurrentLocation
                    ? 'Using ${controller.settings.place.name}${controller.settings.place.accuracyMeters == null ? '' : ' · ±${controller.settings.place.accuracyMeters!.round()} m'}'
                    : 'Share location while using Daybreak, or choose a city.',
                style: const TextStyle(fontSize: 11),
              ),
              enabled: !controller.locating,
              onTap: () async {
                if (await controller.useCurrentLocation() && context.mounted) {
                  onSelected?.call();
                }
              },
            ),
            if (controller.locationError != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(
                  controller.locationError!,
                  style: const TextStyle(fontSize: 12, color: muted),
                ),
              ),
            if (controller.locationIssue == LocationIssue.disabled ||
                controller.locationIssue == LocationIssue.deniedForever)
              TextButton(
                onPressed:
                    () => controller.locationLookup.openSettings(
                      controller.locationIssue!,
                    ),
                child: Text(
                  controller.locationIssue == LocationIssue.disabled
                      ? 'Open location settings'
                      : 'Open app permissions',
                ),
              ),
          ],
        ),
  );
}
