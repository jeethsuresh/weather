import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'interaction_juice.dart';
import '../controller.dart';
import '../models.dart';
import 'weather_style.dart';
import 'sky_weather.dart';
import 'forecast_cards.dart';
import 'forecast_explorer.dart';
import 'forecast_feedback.dart';
import 'forecast_status.dart';
import 'forecast_chart_data.dart';
export 'flip_weather_card.dart';

/// Use the app window, which changes when a Razr opens or closes, rather than
/// physical display pixels or a manufacturer/model check.
bool useCompactWeatherLayout(Size window) =>
    window.height <= 600 && window.width <= 640;

const _paper = Color(0xffe8f2fc);
const _soft = Color(0xffbbd4e9);

class CompactWeatherView extends StatelessWidget {
  const CompactWeatherView({
    super.key,
    required this.controller,
    required this.onPlaces,
    required this.onSettings,
    required this.selection,
  });
  final ForecastSelectionController selection;
  final WeatherController controller;
  final VoidCallback onPlaces, onSettings;

  @override
  Widget build(BuildContext context) {
    final s = controller.settings;
    final f = controller.forecast;
    final now = controller.repository.api.now();
    final hours = f == null ? <HourForecast>[] : upcomingChartHours(f, now);
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light.copyWith(
        statusBarColor: Colors.transparent,
        systemNavigationBarColor: SkyPalette.at(s, f, now).deep,
        systemNavigationBarIconBrightness: Brightness.light,
      ),
      child: Scaffold(
        backgroundColor: SkyPalette.at(s, f, now).deep,
        // Honor all system-reported cutouts and navigation insets on either display.
        body: SafeArea(
          minimum: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(6, 0, 4, 4),
                child: Row(
                  children: [
                    Expanded(
                      child: InkWell(
                        onTap: onPlaces,
                        borderRadius: BorderRadius.circular(14),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 8,
                          ),
                          child: Row(
                            children: [
                              const Icon(
                                Icons.location_on_outlined,
                                size: 17,
                                color: _soft,
                              ),
                              const SizedBox(width: 5),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      s.place.name,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        color: _paper,
                                        fontSize: 16,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                    Text(
                                      f?.source.label ?? 'DAYBREAK',
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        color: _soft,
                                        fontSize: 11,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const Icon(
                                Icons.expand_more,
                                size: 16,
                                color: _soft,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    WeatherActionButton(
                      tooltip: 'Refresh forecast',
                      onPressed:
                          controller.loading
                              ? null
                              : () => controller.refresh(force: true),
                      color: _soft,
                      icon:
                          controller.loading
                              ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: _soft,
                                ),
                              )
                              : const Icon(Icons.refresh, size: 21),
                    ),
                    WeatherActionButton(
                      tooltip: 'Weather settings',
                      onPressed: onSettings,
                      icon: const Icon(Icons.tune, color: _soft, size: 21),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: LayoutBuilder(
                  builder: (context, bounds) {
                    final scale = MediaQuery.textScalerOf(
                      context,
                    ).scale(1).clamp(1.0, 2.5);
                    final cardHeight = (bounds.maxHeight - 42).clamp(
                      246.0,
                      272.0,
                    );
                    return RefreshIndicator(
                      onRefresh: () => controller.refresh(force: true),
                      color: ink,
                      child: ListView(
                        key: PageStorageKey(
                          'compact-weather-scroll-${s.place.id}',
                        ),
                        physics: const AlwaysScrollableScrollPhysics(),
                        padding: const EdgeInsets.fromLTRB(6, 0, 6, 12),
                        children: [
                          OfficialAlerts(
                            forecast: f,
                            place: s.place,
                            now: now,
                            loading: controller.loading,
                            dark: true,
                          ),
                          if (f == null)
                            _EmptyCompact(
                              controller: controller,
                              onPlaces: onPlaces,
                            )
                          else ...[
                            ForecastRefreshFeedback(
                              key: ValueKey('card-current-${s.place.id}'),
                              forecast: f,
                              child: CurrentWeatherCard(
                                selection: selection,
                                forecast: f,
                                settings: s,
                                now: now,
                                compact: true,
                                height: cardHeight * scale,
                              ),
                            ),
                            SkyDetails(
                              settings: s,
                              forecast: f,
                              now: now,
                              dark: true,
                            ),
                            if (controller.error case final error?)
                              _CompactNotice(error),
                            if (f.notice != null) _CompactNotice(f.notice!),
                            if (controller.backgroundError != null)
                              _CompactNotice(controller.backgroundError!),
                            const _CompactHeading(
                              'Hourly forecast · Next 24 hours',
                            ),
                            if (hours.isEmpty)
                              const _CompactNotice(
                                'Your saved hourly forecast has ended. Refresh when you’re online.',
                              )
                            else
                              ForecastExplorer(
                                selection: selection,
                                key: ValueKey('card-hours-${s.place.id}'),
                                forecast: f,
                                now: now,
                                settings: s,
                                compact: true,
                              ),
                            const _CompactHeading(
                              'Daily forecast · High / Low',
                            ),
                            DailyForecastList(
                              key: ValueKey('forecast-days-${s.place.id}'),
                              forecast: f,
                              settings: s,
                              compact: true,
                              now: now,
                            ),
                            if (f.source == WeatherSource.openMeteo)
                              const Text(
                                'Open-Meteo · CC BY 4.0',
                                textAlign: TextAlign.center,
                                style: TextStyle(color: _soft, fontSize: 11),
                              ),
                          ],
                        ],
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CompactHeading extends StatelessWidget {
  const _CompactHeading(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(8, 12, 8, 6),
    child: Text(
      text,
      style: const TextStyle(
        fontSize: 12,
        color: _soft,
        fontWeight: FontWeight.w600,
      ),
    ),
  );
}

class _CompactNotice extends StatelessWidget {
  const _CompactNotice(this.text);
  final String text;
  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.only(bottom: 10),
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: const Color(0xfff6d3b0),
      borderRadius: BorderRadius.circular(16),
    ),
    child: Text(text, style: const TextStyle(color: ink, fontSize: 12)),
  );
}

class _EmptyCompact extends StatelessWidget {
  const _EmptyCompact({required this.controller, required this.onPlaces});
  final WeatherController controller;
  final VoidCallback onPlaces;
  @override
  Widget build(BuildContext context) => Card(
    color: _paper,
    child: Padding(
      padding: const EdgeInsets.all(18),
      child: Column(
        children: [
          const Icon(Icons.wb_sunny_outlined, color: ink, size: 34),
          const SizedBox(height: 12),
          Text(
            controller.error ??
                'Getting the forecast for ${controller.settings.place.name}…',
            textAlign: TextAlign.center,
            style: const TextStyle(color: ink, fontSize: 14),
          ),
          const SizedBox(height: 12),
          if (!controller.loading)
            FilledButton(
              onPressed: () => controller.refresh(force: true),
              child: const Text('Try again'),
            ),
          OutlinedButton(
            onPressed: onPlaces,
            child: const Text('Choose a city'),
          ),
        ],
      ),
    ),
  );
}
