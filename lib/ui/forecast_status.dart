import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

import '../models.dart';
import 'weather_style.dart';

String localReadingTime(Place place, DateTime time) {
  final local = place.local(time);
  return "${DateFormat('EEE, MMM d · h:mm a').format(local)} ${local.timeZoneName}";
}

Future<void> openWeatherLink(BuildContext context, String url) async {
  try {
    await const MethodChannel(
      'dev.jeeth.daybreak/actions',
    ).invokeMethod<void>('openLink', {'url': url});
  } catch (_) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Could not open your browser. Try again.'),
        ),
      );
    }
  }
}

class ForecastReadingTimes extends StatelessWidget {
  const ForecastReadingTimes({
    super.key,
    required this.forecast,
    required this.place,
    required this.now,
    this.selected,
  });

  final Forecast forecast;
  final Place place;
  final DateTime now;
  final HourForecast? selected;

  @override
  Widget build(BuildContext context) {
    final hour = selected;
    final readingLabel = switch (forecast.source) {
      _ when hour != null || forecast.currentIsForecast => 'Forecast for',
      WeatherSource.openMeteo => 'Current estimate for',
      _ => 'Observed',
    };
    final observed = place.local(hour?.time ?? forecast.observedAt);
    final today = place.local(now);
    if (!forecast.staleAt(now) &&
        DateUtils.isSameDay(observed, today) &&
        DateUtils.isSameDay(place.local(forecast.fetchedAt), today)) {
      return DefaultTextStyle.merge(
        style: const TextStyle(color: ink, fontSize: 12),
        child: Wrap(
          alignment: WrapAlignment.center,
          spacing: 12,
          children: [
            Text(
              '$readingLabel ${DateFormat('h:mm a').format(observed)} ${observed.timeZoneName}',
            ),
            Text(
              'Fetched ${age(forecast.fetchedAt, now)}',
              semanticsLabel:
                  'Fetched ${localReadingTime(place, forecast.fetchedAt)}',
            ),
          ],
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '$readingLabel ${localReadingTime(place, hour?.time ?? forecast.observedAt)}',
          style: const TextStyle(color: ink, fontSize: 11),
        ),
        Text(
          '${forecast.savedForecastAt(now) ? 'Saved forecast · fetched' : 'Fetched'} '
          '${localReadingTime(place, forecast.fetchedAt)} (${age(forecast.fetchedAt, now)})',
          style: const TextStyle(color: ink, fontSize: 11),
        ),
        if (hour == null && forecast.oldReadingAt(now))
          Text(
            forecast.currentIsForecast
                ? 'Forecast reading is old'
                : forecast.source == WeatherSource.openMeteo
                ? 'Conditions estimate is old'
                : 'Observation is old',
            style: const TextStyle(
              color: ink,
              fontSize: 11,
              fontWeight: FontWeight.w700,
            ),
          ),
      ],
    );
  }
}

class OfficialAlerts extends StatelessWidget {
  const OfficialAlerts({
    super.key,
    required this.forecast,
    required this.place,
    required this.now,
    required this.loading,
    this.dark = false,
  });

  final Forecast? forecast;
  final Place place;
  final DateTime now;
  final bool loading, dark;

  String detailsUrl(WeatherAlert alert, WeatherSource source) {
    final uri = Uri.tryParse(alert.url ?? '');
    final domain =
        source == WeatherSource.canada ? 'weather.gc.ca' : 'weather.gov';
    if (uri != null &&
        uri.scheme == 'https' &&
        uri.userInfo.isEmpty &&
        (uri.host == domain || uri.host.endsWith('.$domain'))) {
      return uri.toString();
    }
    return source == WeatherSource.canada
        ? 'https://weather.gc.ca/warnings/index_e.html'
        : Uri.https('forecast.weather.gov', '/MapClick.php', {
          'lat': '${place.latitude}',
          'lon': '${place.longitude}',
        }).toString();
  }

  @override
  Widget build(BuildContext context) {
    final data = forecast;
    final alerts = data?.activeAlerts(now) ?? [];
    final checking = data == null && loading;
    final available = data?.officialAlertsAvailable == true;
    final saved = data?.savedForecastAt(now) == true;
    final status = switch (alerts.length) {
      0 when checking => 'Checking official alerts…',
      0 when !available => 'Official alerts unavailable',
      0 when saved => 'No active alerts in the saved forecast',
      0 => 'No active official alerts',
      1 => '1 active official alert',
      final count => '$count active official alerts',
    };
    final hasAlerts = alerts.isNotEmpty;
    final foreground =
        hasAlerts ? ink : (dark ? const Color(0xffbbd4e9) : muted);
    return Container(
      key: const ValueKey('official-alerts'),
      margin: EdgeInsets.only(bottom: hasAlerts ? 10 : 6),
      padding:
          hasAlerts
              ? const EdgeInsets.symmetric(horizontal: 10, vertical: 7)
              : const EdgeInsets.symmetric(vertical: 2),
      decoration: BoxDecoration(
        color: hasAlerts ? const Color(0xffffe8df) : null,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                hasAlerts ? Icons.warning_amber : Icons.info_outline,
                size: 17,
                color: foreground,
              ),
              const SizedBox(width: 7),
              Expanded(
                child: Semantics(
                  liveRegion: true,
                  child: Text(
                    status,
                    style: TextStyle(
                      color: foreground,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
            ],
          ),
          if (hasAlerts && saved)
            const Text(
              'From the saved forecast',
              style: TextStyle(color: ink, fontSize: 11),
            ),
          for (final alert in alerts) ...[
            if (alert.detail.isEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text('${alert.severityLabel} · ${alert.hazard}'),
              )
            else
              ExpansionTile(
                tilePadding: EdgeInsets.zero,
                shape: const Border(),
                title: Text('${alert.severityLabel} · ${alert.hazard}'),
                children: [
                  Align(
                    alignment: Alignment.centerLeft,
                    child: SelectableText(
                      alert.detail,
                      style: const TextStyle(fontSize: 13),
                    ),
                  ),
                ],
              ),
            TextButton.icon(
              onPressed:
                  () =>
                      openWeatherLink(context, detailsUrl(alert, data!.source)),
              icon: const Icon(Icons.open_in_new, size: 15),
              label: const Text('View official details'),
            ),
          ],
        ],
      ),
    );
  }
}
