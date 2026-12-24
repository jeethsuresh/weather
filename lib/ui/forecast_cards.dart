import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'forecast_selection.dart';
import 'forecast_status.dart';
import 'interaction_juice.dart';
import '../models.dart';
import '../sky.dart';
import 'sky_weather.dart';
import 'flip_weather_card.dart';
import 'forecast_chart_data.dart';
import 'weather_charts.dart';
import 'weather_style.dart';

const _paper = Color(0xffe8f2fc);

class CurrentWeatherCard extends StatefulWidget {
  const CurrentWeatherCard({
    super.key,
    required this.forecast,
    required this.settings,
    required this.now,
    this.height = 0,
    this.compact = false,
    this.selection,
  });
  final Forecast forecast;
  final Settings settings;
  final DateTime now;
  final double height;
  final bool compact;
  final ForecastSelectionController? selection;
  @override
  State<CurrentWeatherCard> createState() => _CurrentWeatherCardState();
}

class _CurrentWeatherCardState extends State<CurrentWeatherCard> {
  final ownSelection = ForecastSelectionController();
  @override
  void dispose() {
    ownSelection.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final controller = widget.selection ?? ownSelection;
    final forecast = widget.forecast,
        settings = widget.settings,
        now = widget.now;
    final range = upcomingChartRange(now);
    final hours = range.hoursFrom(forecast);
    final identity = forecastSelectionIdentity(settings, forecast);
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final selected = controller.selected(identity, hours);
        final time = selected?.time ?? now;
        final rain = forecast.nextHourRain(now);
        final scale = MediaQuery.textScalerOf(context).scale(12) / 12;
        final chartHeight = (widget.compact ? 48.0 : 76.0) * scale.clamp(1, 2);
        final readingTimes = ForecastReadingTimes(
          forecast: forecast,
          place: settings.place,
          now: now,
          selected: selected,
        );
        return FlipWeatherCard(
          id: 'current',
          storageId: '${settings.place.id}-${forecast.source.name}-current',
          title:
              selected == null
                  ? '${forecast.currentIsForecast ? 'CURRENT FORECAST' : 'RIGHT NOW'} · °${settings.fahrenheit ? 'F' : 'C'}'
                  : 'FORECAST · ${DateFormat('EEE h:mm a').format(settings.place.local(time))} · °${settings.fahrenheit ? 'F' : 'C'}',
          headerAction:
              selected == null
                  ? null
                  : TextButton(
                    onPressed: controller.showNow,
                    style: TextButton.styleFrom(
                      foregroundColor: ink,
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      minimumSize: const Size(48, 40),
                    ),
                    child: const Text('Now'),
                  ),
          compact: widget.compact,
          background:
              SkyPalette.at(
                settings,
                forecast,
                time,
                summary: selected?.summary,
              ).card,
          height: widget.height,
          footer: readingTimes,
          frontChart: SizedBox(
            height: chartHeight,
            child: TemperatureRangeChart(
              selectedTime: selected?.time,
              hours: hours,
              range: range,
              settings: settings,
            ),
          ),
          backChart: SizedBox(
            height: chartHeight,
            child: WeatherChart(
              key: const ValueKey('precipitation-graph'),
              selectedTime: selected?.time,
              hours: hours,
              range: range,
              settings: settings,
              kind: WeatherChartKind.precipitation,
            ),
          ),
          front: _CurrentFront(
            forecast: forecast,
            settings: settings,
            compact: widget.compact,
            now: time,
            selected: selected,
            signal: controller.signal,
            rain: selected == null ? rain : selected.rain,
          ),
          back: _PrecipitationBack(
            probabilityValue: selected == null ? rain : selected.rain,
            metrics: [
              CardMetric(
                'Wind',
                settings.wind(selected == null ? forecast.wind : selected.wind),
              ),
              CardMetric(
                'Humidity',
                probability(
                  selected == null ? forecast.humidity : selected.humidity,
                ),
              ),
              if (selected == null)
                CardMetric(
                  'Feels like',
                  settings.temperature(forecast.feelsLike),
                ),
            ],
          ),
        );
      },
    );
  }
}

class HourlyForecastStrip extends StatelessWidget {
  const HourlyForecastStrip({
    super.key,
    required this.hours,
    required this.settings,
    this.compact = false,
    this.selectedTime,
    this.onSelected,
  });
  final List<HourForecast> hours;
  final Settings settings;
  final bool compact;
  final DateTime? selectedTime;
  final ValueChanged<HourForecast>? onSelected;
  @override
  Widget build(BuildContext context) {
    final scale =
        MediaQuery.textScalerOf(context).scale(1).clamp(1, 2.5).toDouble();
    final divider = compact ? const Color(0xff3d5972) : const Color(0xffd5e3ee);
    return Container(
      decoration: BoxDecoration(
        color: compact ? const Color(0xff203e59) : Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: divider),
      ),
      clipBehavior: Clip.antiAlias,
      height: 108 * scale,
      child: Material(
        type: MaterialType.transparency,
        child: SingleChildScrollView(
          key: const PageStorageKey('hourly-pips'),
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              for (var i = 0; i < hours.length; i++) ...[
                if (i != 0)
                  VerticalDivider(
                    width: 1,
                    thickness: 1,
                    indent: 8,
                    endIndent: 8,
                    color: divider,
                  ),
                Semantics(
                  selected: selectedTime == hours[i].time,
                  button: onSelected != null,
                  child: InkWell(
                    focusColor:
                        compact
                            ? const Color(0xff517796)
                            : const Color(0xffc7e0f3),
                    onTap:
                        onSelected == null ? null : () => onSelected!(hours[i]),
                    child: _HourPip(
                      key: ValueKey(
                        'hour-pip-${hours[i].time.toIso8601String()}',
                      ),
                      hour: hours[i],
                      settings: settings,
                      first: selectedTime == hours[i].time,
                      dark: compact,
                      width: 68 * scale.clamp(1, 1.8),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class DailyForecastList extends StatelessWidget {
  const DailyForecastList({
    super.key,
    required this.forecast,
    required this.settings,
    this.compact = false,
    this.now,
  });
  final Forecast forecast;
  final Settings settings;
  final bool compact;
  final DateTime? now;
  @override
  Widget build(BuildContext context) {
    final days = upcomingForecastDays(
      forecast,
      settings.place,
      now ?? DateTime.now(),
    );
    final fg = compact ? _paper : ink;
    final secondary = compact ? _paper.withValues(alpha: .65) : muted;
    final divider = compact ? const Color(0xff3d5972) : const Color(0xffd5e3ee);
    final scale =
        MediaQuery.textScalerOf(context).scale(1).clamp(1, 1.5).toDouble();
    Widget reading(double? value, {bool low = false}) => SizedBox(
      width: 36 * scale,
      child: FittedBox(
        fit: BoxFit.scaleDown,
        alignment: Alignment.centerRight,
        child: Text(
          settings.temperature(value),
          style: TextStyle(
            color: low ? secondary : fg,
            fontSize: 16,
            fontWeight: low ? FontWeight.w400 : FontWeight.w600,
          ),
        ),
      ),
    );
    return Container(
      decoration: BoxDecoration(
        color: compact ? const Color(0xff203e59) : Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: divider),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (days.isEmpty)
            Padding(
              padding: const EdgeInsets.all(14),
              child: Text(
                forecast.days.isEmpty
                    ? 'Daily forecast unavailable.'
                    : 'Your saved daily forecast has ended. Refresh when you’re online.',
                style: TextStyle(color: fg),
              ),
            ),
          for (var i = 0; i < days.length; i++) ...[
            if (i > 0)
              Divider(
                height: 1,
                thickness: 1,
                indent: 12,
                endIndent: 12,
                color: divider,
              ),
            Builder(
              builder: (context) {
                final day = days[i];
                final date = forecastDayDate(day, forecast, settings.place);
                return Semantics(
                  key: ValueKey('forecast-day-$i'),
                  label:
                      '${forecastDayHeading(day, forecast, settings.place)}, ${day.summary}, high ${settings.temperature(day.high)}, low ${settings.temperature(day.low)}',
                  excludeSemantics: true,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                    child: LayoutBuilder(
                      builder: (context, bounds) {
                        final stacked =
                            bounds.maxWidth <
                            MediaQuery.textScalerOf(context).scale(12) * 19;
                        final label = SizedBox(
                          width: stacked ? null : 54 * scale,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                date == null
                                    ? day.label
                                    : DateFormat('EEE').format(date),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: fg,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  height: 1.1,
                                ),
                              ),
                              if (date != null)
                                Text(
                                  DateFormat('MMM d').format(date),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: secondary,
                                    fontSize: 11,
                                    height: 1.1,
                                  ),
                                ),
                            ],
                          ),
                        );
                        final details = Row(
                          children: [
                            Icon(
                              weatherIcon(day.summary),
                              size: 18,
                              color:
                                  compact
                                      ? const Color(0xffedbf82)
                                      : const Color(0xffb47b3e),
                            ),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text(
                                day.summary,
                                maxLines: stacked ? null : 1,
                                overflow:
                                    stacked
                                        ? TextOverflow.visible
                                        : TextOverflow.ellipsis,
                                style: TextStyle(color: fg, fontSize: 12),
                              ),
                            ),
                          ],
                        );
                        return Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Row(
                              children: [
                                if (stacked)
                                  Expanded(child: label)
                                else ...[
                                  label,
                                  const SizedBox(width: 8),
                                  Expanded(child: details),
                                ],
                                const SizedBox(width: 8),
                                reading(day.high),
                                const SizedBox(width: 6),
                                reading(day.low, low: true),
                              ],
                            ),
                            if (stacked) ...[
                              const SizedBox(height: 4),
                              details,
                            ],
                          ],
                        );
                      },
                    ),
                  ),
                );
              },
            ),
          ],
        ],
      ),
    );
  }
}

class _CurrentFront extends StatelessWidget {
  const _CurrentFront({
    required this.forecast,
    required this.settings,
    required this.compact,
    required this.now,
    this.selected,
    required this.signal,
    this.rain,
  });
  final HourForecast? selected;
  final int signal;
  final double? rain;
  final Forecast forecast;
  final Settings settings;
  final bool compact;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final summary = selected?.summary ?? forecast.summary;
    final temperature = selected?.temperature ?? forecast.temperature;
    final size = compact ? 32.0 : 44.0;
    final moon =
        SolarDay.at(settings.place, now, forecast).nightAt(now) &&
        conditionKind(summary) == 'sun';
    final degrees = FittedBox(
      fit: BoxFit.scaleDown,
      alignment: Alignment.centerLeft,
      child: Text(
        settings.temperature(temperature.isFinite ? temperature : null),
        style: TextStyle(
          color: ink,
          fontSize: compact ? 58 : 80,
          fontWeight: FontWeight.w300,
          height: 1.05,
          letterSpacing: -3,
        ),
      ),
    );
    final icon = ElasticArt(
      gain: 2,
      child: ElasticPulse(
        signal: signal,
        child:
            moon
                ? MoonDisc(
                  phase: moonPhase(now),
                  southern: settings.place.latitude < 0,
                  size: size,
                )
                : Icon(
                  weatherIcon(summary),
                  size: size,
                  color: const Color(0xff265d83),
                ),
      ),
    );
    final conditions = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          summary,
          style: TextStyle(
            color: ink,
            fontSize: compact ? 16 : 20,
            height: 1.2,
            fontWeight: FontWeight.w600,
          ),
        ),
        if (rain != null || selected != null)
          Text(
            selected == null
                ? 'Next hour · ${probability(rain)} rain chance'
                : '${probability(rain)} rain chance',
            style: TextStyle(
              color: ink,
              height: 1.3,
              fontSize: compact ? 12 : 13,
            ),
          ),
      ],
    );
    return LayoutBuilder(
      builder: (context, bounds) {
        final stack =
            bounds.maxWidth < MediaQuery.textScalerOf(context).scale(14) * 18;
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(flex: 2, child: degrees),
                if (!stack) ...[
                  const SizedBox(width: 6),
                  Expanded(flex: 3, child: conditions),
                ],
                const SizedBox(width: 6),
                icon,
              ],
            ),
            if (stack) conditions,
          ],
        );
      },
    );
  }
}

class CardMetric {
  const CardMetric(this.label, this.value);
  final String label, value;
}

class _PrecipitationBack extends StatelessWidget {
  const _PrecipitationBack({required this.metrics, this.probabilityValue});
  final List<CardMetric> metrics;
  final double? probabilityValue;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            const Icon(Icons.water_drop_outlined, size: 16, color: ink),
            const SizedBox(width: 6),
            const Expanded(
              child: Text(
                'Precipitation chance',
                style: TextStyle(color: ink, fontSize: 13),
              ),
            ),
            Text(
              probability(probabilityValue),
              style: const TextStyle(
                color: ink,
                fontSize: 23,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        LayoutBuilder(
          builder: (context, bounds) {
            final columns = (bounds.maxWidth /
                    (MediaQuery.textScalerOf(context).scale(12) * 7))
                .floor()
                .clamp(1, metrics.length);
            return Wrap(
              runSpacing: 6,
              children: [
                for (final metric in metrics)
                  SizedBox(
                    width: bounds.maxWidth / columns,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          metric.label,
                          style: const TextStyle(color: ink, fontSize: 12),
                        ),
                        Text(
                          metric.value == '—' ? 'Not reported' : metric.value,
                          style: TextStyle(
                            color: ink,
                            fontSize: metric.value == '—' ? 12 : 16,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            );
          },
        ),
      ],
    );
  }
}

class _HourPip extends StatelessWidget {
  const _HourPip({
    super.key,
    required this.hour,
    required this.settings,
    required this.first,
    required this.dark,
    required this.width,
  });
  final HourForecast hour;
  final Settings settings;
  final bool first, dark;
  final double width;
  @override
  Widget build(BuildContext context) {
    final lightText = first || dark;
    final fg = lightText ? _paper : ink;
    final secondary = lightText ? _paper.withValues(alpha: .7) : muted;
    return Semantics(
      excludeSemantics: true,
      label:
          '${localReadingTime(settings.place, hour.time)}, ${hour.summary}, '
          '${settings.temperature(hour.temperature)}, precipitation chance ${probability(hour.rain)}',
      child: Ink(
        width: width,
        padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
        color: first ? ink : Colors.transparent,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              DateFormat(
                'ha',
              ).format(settings.place.local(hour.time)).toLowerCase(),
              style: TextStyle(fontSize: 11, color: secondary),
            ),
            ElasticArt(
              child:
                  SolarDay.at(settings.place, hour.time).nightAt(hour.time) &&
                          conditionKind(hour.summary) == 'sun'
                      ? ExcludeSemantics(
                        child: MoonDisc(
                          phase: moonPhase(hour.time),
                          southern: settings.place.latitude < 0,
                          size: 20,
                        ),
                      )
                      : Icon(
                        weatherIcon(hour.summary),
                        size: 20,
                        color:
                            lightText
                                ? const Color(0xffffcb88)
                                : const Color(0xffc29154),
                      ),
            ),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                hour.temperature.isFinite
                    ? settings.temperature(hour.temperature)
                    : '—',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w500,
                  color: fg,
                ),
              ),
            ),
            Text(
              probability(hour.rain),
              style: TextStyle(fontSize: 12, color: secondary),
            ),
          ],
        ),
      ),
    );
  }
}
