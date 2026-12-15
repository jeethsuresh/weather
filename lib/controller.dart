import 'dart:async';
import 'package:flutter/foundation.dart';
import 'models.dart';
import 'repository.dart';
import 'location.dart';

typedef WidgetPublisher =
    Future<void> Function(WeatherRepository, Settings, Forecast?);

class WeatherController extends ChangeNotifier {
  WeatherController(
    this.repository, {
    required this.publish,
    required this.schedule,
    LocationLookup? locationLookup,
  }) : locationLookup = locationLookup ?? DeviceLocationLookup(repository.api);
  final WeatherRepository repository;
  final WidgetPublisher publish;
  final LocationLookup locationLookup;
  bool locating = false;
  String? locationError;
  LocationIssue? locationIssue;
  int _locationRevision = 0;
  final Future<void> Function(bool) schedule;
  Settings settings = const Settings();
  Forecast? forecast;
  String? error, backgroundError;
  bool loading = true, initialized = false;
  int _revision = 0;
  bool _disposed = false;
  Future<void> _settingsWrite = Future.value();
  Future<void> _widgetWrite = Future.value();

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  Future<void> initialize() async {
    settings = await repository.settings();
    forecast = await repository.cached(settings);
    final cached = forecast;
    final selected = settings;
    initialized = true;
    _notify();
    await _schedule();
    if (cached != null && _revision == 0 && !_disposed) {
      await _publish(selected, cached);
    }
    if (_revision == 0 && !_disposed) await refresh();
  }

  Future<void> _schedule() async {
    try {
      await schedule(settings.hourly);
      backgroundError = null;
    } catch (_) {
      backgroundError =
          'Background checks could not be scheduled. Open the app to refresh.';
    }
    _notify();
  }

  Future<void> refresh({bool force = false}) async {
    final revision = ++_revision;
    final selected = settings;
    loading = true;
    error = null;
    _notify();
    try {
      await _settingsWrite;
      if (revision != _revision || _disposed) return;
      if (forecast == null) {
        final cached = await repository.cached(selected);
        if (revision != _revision || _disposed) return;
        forecast = cached;
        if (cached != null) _notify();
      }
      final value = await repository.refresh(selected, force: force);
      if (revision != _revision || _disposed) return;
      forecast = value;
      await _publish(selected, value);
    } catch (_) {
      if (revision != _revision || _disposed) return;
      error =
          forecast == null
              ? 'Couldn’t get the weather. Check your connection or try another source.'
              : 'Couldn’t refresh. Showing your saved forecast.';
    } finally {
      if (revision == _revision) {
        loading = false;
        _notify();
      }
    }
  }

  Future<void> selectPlace(Place place) {
    final preferred =
        place.id == settings.place.id
            ? settings.source
            : settings.citySources[place.id] ?? WeatherSource.auto;
    return update(
      settings.copyWith(
        place: place,
        source: preferred.supports(place) ? preferred : WeatherSource.auto,
      ),
    );
  }

  Future<void> update(Settings value) async {
    final previous = settings;
    final placeChanged =
        value.place.id != previous.place.id ||
        value.place.isCurrentLocation != previous.place.isCurrentLocation;
    if (placeChanged) {
      ++_locationRevision;
      locationError = null;
      locationIssue = null;
    }
    final weatherChanged = value.cacheKey != previous.cacheKey;
    final sources = {...previous.citySources};
    // Migrate the active preference from settings saved by earlier versions.
    if (previous.source != WeatherSource.auto) {
      sources[previous.place.id] = previous.source;
    }
    if (value.source == WeatherSource.auto) {
      sources.remove(value.place.id);
    } else {
      sources[value.place.id] = value.source;
    }
    final recent = [
      if (!value.place.isCurrentLocation) value.place,
      if (!previous.place.isCurrentLocation &&
          previous.place.id != value.place.id)
        previous.place,
      ...previous.recentPlaces.where(
        (p) => p.id != value.place.id && p.id != previous.place.id,
      ),
    ];
    value = value.copyWith(
      citySources: sources,
      recentPlaces: recent.take(8).toList(),
    );
    final revision = ++_revision;
    settings = value;
    if (weatherChanged) forecast = null;
    loading = forecast == null;
    error = null;
    final selected = value;
    final save = _settingsWrite.then((_) => repository.saveSettings(selected));
    _settingsWrite = save.then<void>((_) {}, onError: (Object error) {});
    _notify();
    try {
      await save;
    } catch (_) {
      if (revision != _revision || _disposed) return;
      loading = false;
      error = 'Couldn’t save your weather settings.';
      _notify();
      return;
    }
    if (revision != _revision || _disposed) return;
    if (forecast == null) {
      final cached = await repository.cached(value);
      if (revision != _revision || _disposed) return;
      forecast = cached;
    }
    loading = forecast == null;
    _notify();
    // Clear old-city widget data immediately, even when the new city is offline.
    await _publish(value, forecast);
    if (revision != _revision || _disposed) return;
    await _schedule();
    if (revision != _revision || _disposed) return;
    if (weatherChanged || forecast == null) await refresh();
  }

  Future<void> _publish(Settings s, Forecast? value) {
    final revision = _revision;
    return _widgetWrite = _widgetWrite.then((_) async {
      if (revision != _revision || _disposed) return;
      try {
        await publish(repository, s, value);
      } catch (_) {
        backgroundError =
            'The widget could not be updated. Your forecast is still available here.';
        _notify();
      }
    });
  }

  Future<bool> useCurrentLocation({bool requestPermission = true}) async {
    if (locating) return false;
    final revision = ++_locationRevision;
    locating = true;
    locationError = null;
    locationIssue = null;
    _notify();
    try {
      final place = await locationLookup.locate(
        requestPermission: requestPermission,
      );
      if (_disposed || revision != _locationRevision) return false;
      await selectPlace(place);
      return true;
    } on LocationFailure catch (failure) {
      if (_disposed || revision != _locationRevision) return false;
      locationError = failure.message;
      locationIssue = failure.issue;
    } catch (_) {
      if (_disposed || revision != _locationRevision) return false;
      locationError =
          'Couldn’t get your location. Your saved area is unchanged.';
      locationIssue = LocationIssue.unavailable;
    } finally {
      locating = false;
      _notify();
    }
    return false;
  }

  Future<void> resume() async {
    await refresh();
    if (!_disposed && settings.place.isCurrentLocation) {
      await useCurrentLocation(requestPermission: false);
    }
  }

  @override
  void dispose() {
    _disposed = true;
    repository.close();
    super.dispose();
  }
}
