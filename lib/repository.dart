import 'dart:convert';
import 'models.dart';
import 'storage.dart';
import 'weather_api.dart';

class WeatherRepository {
  WeatherRepository(this.store, this.api);
  factory WeatherRepository.device() {
    final store = DeviceStore();
    return WeatherRepository(store, WeatherApi(HttpTransport(), store));
  }
  final LocalStore store;
  final WeatherApi api;

  Future<Settings> settings() async {
    try {
      final s = await store.read('settings.v1');
      return s == null ? const Settings() : Settings.fromJson(jsonDecode(s));
    } catch (_) {
      return const Settings();
    }
  }

  Future<void> saveSettings(Settings s) =>
      store.write('settings.v1', jsonEncode(s.toJson()));
  Future<Forecast?> cached(Settings s, {bool forRefresh = false}) async {
    try {
      final data = await store.read(s.cacheKey);
      if (data == null) return null;
      final saved = jsonDecode(data) as Json;
      // Show pre-upgrade data offline, but try the station model on first use.
      if (forRefresh &&
          saved['source'] == WeatherSource.canada.name &&
          !saved.containsKey('temperatureModelRun')) {
        return null;
      }
      return Forecast.fromJson(saved);
    } catch (_) {
      return null;
    }
  }

  Future<Forecast> refresh(Settings s, {bool force = false}) async {
    final old = force ? null : await cached(s, forRefresh: true);
    if (old != null) {
      final now = api.now();
      // Recheck for new observations and model runs on foreground resume.
      final lifetime =
          old.source == WeatherSource.canada
              ? const Duration(minutes: 15)
              : const Duration(hours: 1);
      if (now.difference(old.fetchedAt) < lifetime && !old.staleAt(now)) {
        return old;
      }
    }
    final fresh = await api.fetch(s);
    // A location/source-specific key prevents a background task from replacing a
    // different place's forecast while the user changes cities in the foreground.
    await store.write(s.cacheKey, jsonEncode(fresh.toJson()));
    return fresh;
  }

  void close() => api.http.close();
}
