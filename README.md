# Daybreak

Daybreak is a local weather app for Android, iOS and macOS. It uses Flutter for forecasts, native Kotlin widgets on Android and WidgetKit on iOS. No account, API keys, app backend, ads, or analytics.

## Install

Download **daybreak-android-arm64.apk** from the [latest GitHub release](https://github.com/jeethsuresh/weather/releases/latest) and install it on the phone. Android may ask you to allow installation from the browser or file manager you use. Open Daybreak, choose a city, then use **Settings → Home-screen widgets** (or long-press the launcher → Widgets → Daybreak).

GitHub releases are signed with a dedicated Daybreak release key. Every update keeps the same package ID and signing certificate. If you already installed the earlier locally provided APK signed with the development key, uninstall that version once before installing the GitHub release. Subsequent GitHub releases update in place.

On macOS, get the signed, notarized universal app from [Private Store](https://apps.gravitas.cool/apps/daybreak). Daybreak includes an iOS app and a WidgetKit extension. The repository’s **Signed iOS build** workflow packages both targets for TestFlight distribution. On iOS, add Daybreak from the Home Screen widget gallery in small, medium or large.

## Razr cover screen

Short app windows (600 logical pixels tall or less) automatically use a compact, vertically scrolling card layout. Opening the phone returns to the full forecast. There is no portrait lock. The compact layout honors Android's reported camera-cutout and navigation safe insets.

Tap the current weather card, including either graph, to flip between temperature and rain. The back shows wind, humidity and the feels-like temperature. Tap an hour in the strip to see its forecast. Flipping the card keeps that hour selected. Tap **Now** to return to current conditions.

Both graphs span the next 24 hours across midnight and daylight-saving changes. The temperature line starts at the first forecast hour. The current observation stays separate. The 24-hour high and low show the first local time each extreme occurs on the graph. Missing hours leave gaps. The hourly strip shows future hours and highlights only a selected forecast. The Canadian hourly heading shows the temperature model run time or city forecast issue time when available. An overnight forecast with only a low is labeled separately in the daily list. The card keeps its face when scrolling and folding. Reduced motion disables its flip animation.

Tests cover short and square windows, simulated camera insets, larger text and opening or closing the phone. Motorola's exact camera cutouts and external-panel behavior still need a check on the physical Razr.

## Weather sources

- **Canada:** [Environment and Climate Change Canada / MSC GeoMet](https://eccc-msc.github.io/open-data/), using the real-time City Page Weather JSON collection. When an active alert provides only a report link, Daybreak checks the [weather alerts feed](https://eccc-msc.github.io/open-data/en/msc-data/alerts/readme_alerts-geomet/) at the forecast station and matches the event ID. Expand the alert to read the official text, saved with the forecast for offline use. If the text cannot be matched, the official report link remains available. The collection is experimental; automatic mode falls back if it fails. Nearby forecast cities are resolved on device and their identifiers cached. The selected forecast city is shown under the source.
- **US:** [NOAA National Weather Service](https://www.weather.gov/documentation/services-web-api), using `/points`, SI hourly and daily forecasts, and point-filtered active alerts. The app sends the required identifying User-Agent. The main temperature is the current hourly **forecast**, labelled accordingly.
- **Worldwide / fallback:** [Weather data by Open-Meteo](https://open-meteo.com/), [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/). Its key-free endpoint is for non-commercial use. City search uses Open-Meteo’s geocoding service and [GeoNames](https://www.geonames.org/) data, also CC BY 4.0.

For Canadian hourly temperatures, Daybreak checks [Environment Canada’s station-adjusted HRDPS forecasts](https://api.weather.gc.ca/collections/prognos-hrdps-realtime) using the public observation station code. It selects the latest complete model run for that station, up to 12 hours old and newer than the city forecast when its issue time is known. The app matches the forecast times in UTC. If no run qualifies or the request fails, the whole temperature series comes from the city forecast. The graph, hourly strip, selected hour and widget use the same series. The current observation, weather descriptions, precipitation chances, wind, daily forecasts and alerts still come from City Page Weather. Its overnight low can differ from the minimum of the next 24 hourly temperatures.

Canadian forecasts saved before 1.9.5 are refreshed on first use, with the offline copy retained. Reopening the app checks again after 15 minutes for Canadian forecasts. Scheduled background checks remain hourly.

Automatic mode prefers the national service for Canadian and US cities, then Open-Meteo. Manual selection uses the chosen service and reports failure without silently changing sources. No missing measurement is presented as zero. ECCC’s wind chill is ignored outside its applicable temperature range. Official alerts depend on the national feed and are unavailable with Open-Meteo. The app does not send alert notifications.

## Sky and warning edges

The app and native widgets follow current conditions: sky blue in sunshine,
blue-gray under clouds or fog, and gray in rain or thunderstorms. Clear nights
replace the current sun icon with an approximate moon phase; the phase name also
appears in the app. The full and compact forecasts show local sunrise and sunset,
and the detailed widget includes both times. Provider times are used for their
matching local day. Other days and providers use offline estimates from
[NOAA's solar equations](https://gml.noaa.gov/grad/solcalc/solareqns.PDF).
Polar day/night are named instead of inventing rise or set times. The moon is a
mean-cycle illustration, mirrored in the southern hemisphere; it does not predict
moonrise, visibility or the Moon's position in the sky.

Active cold/frost, wind and thunderstorm alerts add stationary ice-crystal, wind
and lightning edges. Multiple hazards can coexist. The artwork leaves controls
usable and supplements the existing official alert text and colours. It clears
when alerts expire on redraw, including native redraws while offline. Forecast
conditions alone never generate warning edges; Open-Meteo supplies no official
alerts. The app rechecks the sky and alert expiry each foreground minute; widgets
update during Android’s ordinary widget redraws and iOS WidgetKit timeline updates.

## Local data and refresh

Settings and successful forecasts are stored locally. Forecasts are keyed by coordinates and source. The background isolate uses uncached preferences. Switching cities clears the previous city’s widget content immediately. Cache writes do not replace settings. Failed fetches preserve the last successful timestamp and forecast. Android cloud backup and device transfer are disabled for app data.

The device contacts the weather services directly over HTTPS. Those services receive its IP address and requested coordinates; city search receives the search text. Open-Meteo also receives coordinates for the timezone lookup, and the platform geocoder can resolve the area name. Toronto is the initial city. **Use current location** in the city picker or settings requests foreground location permission and a fresh position fix. Approximate location is accepted if that is what the user shares; its reported accuracy is shown in the picker. The app stores the coordinates locally, resolves the area name through the platform geocoder where available, and resolves the timezone through Open-Meteo. It rechecks location when the app resumes if current-location mode is selected. Hourly background weather uses the last saved coordinates and never requests background location. Denying permission, disabling location services or timing out keeps the saved area unchanged; manual city selection always remains available.

WorkManager requests a network-connected check every hour and survives ordinary process death and reboot. Android Doze, battery restrictions, force-stop, and connectivity can delay execution. This is an hourly request, not an exact alarm. Opening the app catches up; pull to refresh forces a request. Turning off hourly checks cancels periodic work. Unit and source choices also apply to the widget.

Android offers three home-screen widgets. The **1×1** shows temperature and an icon. The **2×1** adds conditions. The **2×2** stacks the high, current temperature and low beside the icon and 12-hour graph. It also shows wind speed, precipitation chance for the nearest forecast hour, sun times, active weather alerts and the age of the last update.

All three widgets read the same saved forecast and open Daybreak when tapped. The small widgets turn the temperature amber when the forecast is stale. The 2×2 uses the next 12 hours for its high and low, so they may differ from the app’s 24-hour values. On each redraw, expired alerts and hours drop out. Missing readings display “—”. Neither the widget nor the app is an emergency warning system.

## Develop

The tested toolchain is Flutter `3.32.0-0.2.pre` / Dart `3.8.0-278.1.beta`, JDK 17+, Android API 36, Android NDK `27.0.12077973`. Minimum Android version is 7.0 (API 24). Dependencies are locked in `pubspec.lock`; dynamic AndroidX dependencies from `home_widget` are pinned to stable compatible versions in `android/build.gradle.kts`.

```sh
flutter --no-version-check pub get --enforce-lockfile
flutter --no-version-check analyze
flutter --no-version-check test --reporter expanded
flutter --no-version-check test test/live_weather_test.dart --dart-define=LIVE_WEATHER=true --reporter expanded
flutter --no-version-check run
flutter --no-version-check build apk --debug --target-platform android-arm64
(cd android && ./gradlew --init-script ../tool/ci/robolectric-mirror.init.gradle :app:testDebugUnitTest :app:lintDebug)
flutter --no-version-check build apk --release --target-platform android-arm64
```

`--no-version-check` avoids a hanging online SDK update check on this Mac. It does not disable dependency verification.

Tests cover real provider fixtures, source routing and fallback, missing data, unit conversion, active/expired alerts, source-specific offline caching, manual refresh, corrupt-cache recovery, unit-change refresh races, DST, city search, and layouts at 320/390/480dp with larger text. Native widget tests cover graph extrema, alert priority and expiry, saved-snapshot updates, pill rendering and unchanged content positions at two widget widths. Widget tests cover metric/imperial snapshots, missing versus zero readings, expired hours, clearing a location, publishing all three providers, and rejecting an old location/unit refresh. Additional tests cover compact square/short windows, simulated camera insets, independent flip state while scrolling, reduced motion, open/close resizing, keyboard-constrained city search, GPS permission denial, approximate fixes, stale-location rejection and picker dismissal during a pending fix. The optional live suite makes actual requests to all three weather services and geocoding. Test fixtures include public responses from October 18 and December 26, 2026. The York replay checks the observation, hourly station temperatures, graph, selected hour, and widget data together.

Source map: `lib/weather_api.dart` (requests/decoders), `lib/repository.dart` and `lib/storage.dart` (local persistence), `lib/background.dart` (periodic work/widget publishing), `lib/controller.dart` (foreground state), `lib/location.dart` (foreground position and permission flow), `lib/ui/weather_screen.dart` (full forecast and sheets), `lib/ui/compact_weather.dart` (cover-screen cards), and `android/app/src/main/kotlin/dev/jeeth/local_weather/WeatherWidgetProvider.kt` (widget).

The iOS project includes `Runner` and `DaybreakWidgets`, which share a local snapshot through the Daybreak app group. Build iOS and macOS on macOS with Xcode and CocoaPods.

```sh
flutter --no-version-check build ios --simulator --debug --no-pub
flutter --no-version-check build macos --release --no-pub
```

## GitHub releases and future updates

Repository: [jeethsuresh/weather](https://github.com/jeethsuresh/weather). Android releases contain `daybreak-android-arm64.apk`, `SHA256SUMS`, the signed build’s manifest and `changelog.json`. Download the APK from the public release assets. The source stays on GitHub; the app still has no backend.

Increase both the version name and build number in `pubspec.yaml`, then push or merge to `main`. GitHub's **Signed Android release** workflow automatically tests, signs with the permanent Daybreak key, verifies the APK and publishes the new version. The signing credentials are stored in the main-only `android-release` GitHub environment. macOS publishing uses the version and notes in `desktop-release.config.json` and runs when that file changes on `main`.

See [signed Android releases](ANDROID_RELEASES.md) for verification-only builds, secret maintenance and the release manifest. The protected original key remains the backup. Debug builds do not require it.

### Signing configuration

Local release builds read the untracked `android/key.properties` file; see `android/key.properties.example`. Release builds fail if signing is missing rather than using an unrelated development key. The dedicated keystore and local credentials are in the ignored `.signing/` directory on the original build machine. Back up that directory securely; do not commit it or add it to release assets. Debug builds do not require the release key.

The public certificate fingerprint is committed as `android/release-certificate.sha256`, so every build can verify the permanent certificate. GitHub signing uses encrypted `android-release` environment secrets restricted to `main`; the original protected local key remains the backup.
