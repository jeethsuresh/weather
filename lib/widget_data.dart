import 'package:intl/intl.dart';
import 'package:timezone/timezone.dart' as tz;
import 'models.dart';
import 'sky.dart';

/// One cached snapshot shared by all three native widget sizes.
const widgetProviders = [
  'TemperatureWidgetProvider',
  'SummaryWidgetProvider',
  'WeatherWidgetProvider',
];

Json widgetPayload(Settings settings, Forecast? forecast, DateTime now) {
  final fetchedDay =
      forecast == null ? null : settings.place.local(forecast.fetchedAt);
  final dateFormat = DateFormat('yyyy-MM-dd');
  return {
    'place': settings.place.name,
    'timeZone': settings.place.timezone,
    'latitude': settings.place.latitude,
    'longitude': settings.place.longitude,
    'sunrise': forecast?.sunrise?.millisecondsSinceEpoch,
    'sunset': forecast?.sunset?.millisecondsSinceEpoch,
    'unit': settings.fahrenheit ? 'F' : 'C',
    'temperature': settings.temperature(forecast?.temperature),
    'summary': forecast?.summary ?? 'Tap to set up',
    'source': forecast?.source.label ?? 'Daybreak',
    'wind': settings.wind(forecast?.wind),
    'fetchedAt': forecast?.fetchedAt.millisecondsSinceEpoch ?? 0,
    'observedAt': forecast?.observedAt.millisecondsSinceEpoch ?? 0,
    'days':
        forecast?.days.map((day) {
          // Old caches do not carry dates. Only infer the issue day's range when
          // its label explicitly matches; never borrow tomorrow's high or low.
          final label = day.label.toLowerCase();
          final legacyToday =
              fetchedDay != null &&
              (label == 'today' ||
                  label == 'tonight' ||
                  label == DateFormat('EEEE').format(fetchedDay).toLowerCase());
          return {
            'date':
                day.date ??
                (legacyToday ? dateFormat.format(fetchedDay) : null),
            'high': settings.temperature(day.high),
            'low': settings.temperature(day.low),
          };
        }).toList() ??
        [],
    'hours':
        forecast
            ?.upcoming(now)
            .map(
              (hour) => {
                'timestamp': hour.time.millisecondsSinceEpoch,
                'time':
                    DateFormat(
                      'ha',
                    ).format(settings.place.local(hour.time)).toLowerCase(),
                'temperature':
                    settings.fahrenheit
                        ? hour.temperature * 9 / 5 + 32
                        : hour.temperature,
                'temperatureText': settings.temperature(hour.temperature),
                'rain': hour.rain == null ? null : '${hour.rain!.round()}%',
              },
            )
            .toList() ??
        [],
    'officialAlertsAvailable': forecast?.officialAlertsAvailable ?? false,
    'alerts': [
      for (final alert in forecast?.activeAlerts(now) ?? <WeatherAlert>[])
        widgetAdvisory(alert),
    ],
    'kind': forecast == null ? 'unknown' : conditionKind(forecast.summary),
  };
}

Json iosWidgetPayload(Settings settings, Forecast? forecast, DateTime now) {
  final payload = widgetPayload(settings, forecast, now);
  final place = settings.place;
  final local = place.local(now);
  final solarDays = <Json>[];
  for (var offset = 0; offset < 3; offset++) {
    final date =
        local is tz.TZDateTime
            ? tz.TZDateTime(
              local.location,
              local.year,
              local.month,
              local.day + offset,
            )
            : DateTime.utc(local.year, local.month, local.day + offset);
    final solar = SolarDay.at(place, date, forecast);
    solarDays.add({
      'date': date.millisecondsSinceEpoch,
      'sunrise': solar.sunrise?.millisecondsSinceEpoch,
      'sunset': solar.sunset?.millisecondsSinceEpoch,
      'polarDay': solar.polarDay,
    });
  }
  return {...payload, 'solarDays': solarDays};
}

Json widgetAdvisory(WeatherAlert alert) {
  final type = (alert.type.isEmpty ? alert.title : alert.type).toLowerCase();
  final label =
      type.contains('warning')
          ? 'Warning'
          : type.contains('watch')
          ? 'Watch'
          : type.contains('advisory')
          ? 'Advisory'
          : 'Alert';
  final officialColour = alert.colour.trim().toLowerCase();
  final colour =
      const ['red', 'orange', 'yellow'].contains(officialColour)
          ? officialColour
          : switch (label) {
            'Warning' => 'red',
            'Watch' => 'orange',
            'Advisory' => 'yellow',
            _ => 'blue',
          };
  return {
    'title': alert.title,
    // NWS event is the hazard; its headline includes issue times and regions.
    // ECCC type is only warning/watch/advisory, so native code uses description.
    'event': alert.type,
    'colour': colour,
    'expires': alert.expires?.millisecondsSinceEpoch,
  };
}
