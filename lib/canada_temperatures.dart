import 'models.dart';

/// Environment Canada's station-adjusted HRDPS air temperature forecasts.
/// Citypage uses three-character station codes, PROGNOS uses e.g. CYYZ.
String? canadianStation(Json feature) {
  if (feature case {
    'properties': {
      'currentConditions': {'station': {'code': {'en': String code}}},
    },
  }) {
    final id = code.trim().toUpperCase();
    if (RegExp(r'^[A-Z0-9]{3}$').hasMatch(id)) return 'C$id';
    if (RegExp(r'^C[A-Z0-9]{3}$').hasMatch(id)) return id;
  }
  return null;
}

Uri temperatureQuery(String station, DateTime now) {
  final start = now.toUtc();
  final end = start.add(const Duration(hours: 24));
  return Uri.https(
    'api.weather.gc.ca',
    '/collections/prognos-hrdps-realtime/items',
    {
      'f': 'json',
      'ade_id': station,
      'variable': 'AirTemp',
      'datetime': '${start.toIso8601String()}/${end.toIso8601String()}',
      'sortby': '-reference_datetime',
      'limit': '75',
      'skipGeometry': 'true',
      'properties':
          'ade_id,reference_datetime,forecast_datetime,forecast_value,unit,variable',
    },
  );
}

class StationTemperatures {
  StationTemperatures(this.run, this.celsius);
  final DateTime run;
  final Map<DateTime, double> celsius;

  // A run can be published in pieces. Never splice different runs, stations,
  // or the older city temperatures into a single temperature curve.
  static StationTemperatures? newest({
    required Json data,
    required String station,
    required DateTime now,
    required DateTime? cityIssuedAt,
    required List<HourForecast> hours,
  }) {
    final features = data['features'];
    if (features is! List) return null;
    final end = now.add(const Duration(hours: 24));
    final target = {
      for (final hour in hours)
        if (hour.time.isAfter(now) && !hour.time.isAfter(end))
          hour.time.toUtc(),
    };
    if (target.isEmpty) return null;
    final runs = <DateTime, Map<DateTime, double>>{};
    final ambiguous = <DateTime>{};
    for (final feature in features) {
      if (feature case {
        'properties': {
          'ade_id': String id,
          'variable': 'AirTemp',
          'unit': 'K',
          'reference_datetime': String reference,
          'forecast_datetime': String valid,
          'forecast_value': num kelvin,
        },
      }) {
        final run = DateTime.tryParse(reference);
        final time = DateTime.tryParse(valid);
        if (id != station ||
            run == null ||
            !run.isUtc ||
            time == null ||
            !target.contains(time) ||
            run.isAfter(now) ||
            now.difference(run) > const Duration(hours: 12) ||
            (cityIssuedAt != null && !run.isAfter(cityIssuedAt)) ||
            !kelvin.isFinite ||
            kelvin < 173.15 ||
            kelvin > 338.15) {
          continue;
        }
        final values = runs.putIfAbsent(run, () => {});
        final value = kelvin - 273.15;
        if (values.containsKey(time) && values[time] != value) {
          ambiguous.add(run);
        }
        values[time] = value;
      }
    }
    final complete =
        runs.keys
            .where(
              (run) =>
                  !ambiguous.contains(run) &&
                  runs[run]!.length == target.length,
            )
            .toList()
          ..sort((a, b) => b.compareTo(a));
    if (complete.isEmpty) return null;
    return StationTemperatures(complete.first, runs[complete.first]!);
  }
}
