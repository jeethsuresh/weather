# Daybreak

Daybreak is a local weather app for Android, iOS and macOS. It uses Flutter for forecasts, native Kotlin widgets on Android and WidgetKit on iOS. No account, API keys, app backend, ads, or analytics.

## Install

Download **daybreak-android-arm64.apk** from the [latest GitHub release](https://github.com/jeethsuresh/weather/releases/latest) and install it on the phone. Android may ask you to allow installation from the browser or file manager you use. Open Daybreak, choose a city, then use **Settings → Home-screen widgets** (or long-press the launcher → Widgets → Daybreak).

GitHub releases are signed with a dedicated Daybreak release key. Every update keeps the same package ID and signing certificate. If you already installed the earlier locally provided APK signed with the development key, uninstall that version once before installing the GitHub release. Subsequent GitHub releases update in place.

On macOS, get the signed, notarized universal app from [Private Store](https://apps.gravitas.cool/apps/daybreak). Daybreak includes an iOS app and a WidgetKit extension. The repository’s **Signed iOS build** workflow packages both targets for TestFlight distribution. On iOS, add Daybreak from the Home Screen widget gallery in small, medium or large.

## Razr cover screen

Short app windows up to 640 × 600 logical pixels use a compact, vertically scrolling layout. Daybreak opts into small cover displays. On a 2025 Razr, [Motorola’s external display settings](https://help.motorola.com/hc/5522/15/na/en-us/CG1005867902.html) control which apps appear and continue when the phone closes. Opening the phone returns to the full forecast. There is no portrait lock. The compact layout honors Android's reported camera-cutout and navigation safe insets.

Both the main and cover layouts show a compact, horizontally scrolling strip of connected hourly cells, including the time, conditions icon, temperature and precipitation chance. The main temperature graph always spans the next 24 hours, including across midnight and daylight-saving changes. The time axis stays fixed even when hourly coverage is incomplete. The current card always uses the highest and lowest available temperatures on its 24-hour graph for its high and low. Use **Temperature** or **Rain & wind** to flip between the two 24-hour charts. The temperature face includes the next-hour rain chance when available. Select an hour to bring its reading into view on either face. Tap **Now** to return to current weather. Tab and Enter work in the strip. Plots use saved hourly data with gaps preserved. The daily forecast lists each calendar date with its conditions, high and low. Expiry follows midnight in the selected city, including across daylight-saving changes. Missing readings display “—”, and cached data from older versions remains readable. The current card's face survives scrolling and folding, and reduced-motion settings disable its flip animation.

Flutter tests exercise the 2025 Razr’s 1056 × 1066 and 1080 × 2640 pixel display sizes at a simulated 420 dpi, an 84 dp camera inset, larger text and resizing during city search. Motorola's exact camera cutouts and external-panel behavior still need a check on the physical Razr. On macOS, resize the forecast window or use the menu to open Cities, refresh or open Settings with Command–L, Command–R or Command–comma.

## Weather sources

- **Canada:** [Environment and Climate Change Canada / MSC GeoMet](https://eccc-msc.github.io/open-data/), using the real-time City Page Weather JSON collection. The collection is experimental; automatic mode falls back if it fails. Nearby forecast cities are resolved on device and their identifiers cached. The selected forecast city is shown under the source.
- **US:** [NOAA National Weather Service](https://www.weather.gov/documentation/services-web-api), using `/points`, SI hourly and daily forecasts, and point-filtered active alerts. The app sends the required identifying User-Agent. The main temperature is the current hourly **forecast**, labelled accordingly.
- **Worldwide / fallback:** [Weather data by Open-Meteo](https://open-meteo.com/), [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/). Its key-free endpoint is for non-commercial use. City search uses Open-Meteo’s geocoding service and [GeoNames](https://www.geonames.org/) data, also CC BY 4.0.

Automatic mode prefers the national service for Canadian and US cities, then Open-Meteo. Manual choices are saved per city. The header shows the provider in use, and Daybreak explains when Automatic switches providers. Recent cities and their saved forecasts can be reopened offline. No missing measurement is presented as zero. ECCC’s wind chill is ignored outside its applicable temperature range. Active official alerts and unavailable coverage appear above the forecast. On the cover display, a confirmed empty alert feed follows the current conditions. It shows the active count and each alert’s severity and hazard, with a link to official details. A successful empty feed and unavailable coverage have distinct statuses. Automatic fallback to Open-Meteo also shows unavailable coverage. Daybreak does not send alert notifications.

## Sky and warning edges

The app and native widgets follow current conditions: sky blue in sunshine,
blue-gray under clouds or fog, and gray in rain or thunderstorms. Clear nights
replace the current sun icon with an approximate moon phase; the phase name also
appears in the app. The full and compact forecasts show local sunrise and sunset,
and the detailed widget includes both times when height allows. Provider times are used for their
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

Settings and successful forecasts are stored locally. The forecast card shows the city’s local reading time and how recently the data was fetched. Saved and older readings include full dates and times. An old observation can be identified even when the latest fetch succeeded recently. Forecasts are keyed by coordinates and source. The background isolate uses uncached preferences; switching cities clears old-city widget content immediately. Cache writes do not replace settings. Failed fetches preserve the last successful timestamp and forecast. Android cloud backup and device transfer are disabled for app data.

The device contacts the weather services directly over HTTPS. Those services receive its IP address and requested coordinates; city search receives the search text. Open-Meteo also receives coordinates for the timezone lookup, and the platform geocoder can resolve the area name. Toronto is the initial city. **Use current location** in the city picker or settings requests foreground location permission and a fresh position fix. Approximate location is accepted if that is what the user shares; its reported accuracy is shown in the picker. The app stores the coordinates locally, resolves the area name through the platform geocoder where available, and resolves the timezone through Open-Meteo. It rechecks location when the app resumes if current-location mode is selected. Hourly background weather uses the last saved coordinates and never requests background location. Denying permission, disabling location services or timing out keeps the saved area unchanged; manual city selection always remains available.

WorkManager requests a network-connected check every hour and survives ordinary process death and reboot. Android Doze, battery restrictions, force-stop, and connectivity can delay execution. This is an hourly request, not an exact alarm. Opening the app catches up; pull to refresh forces a request. Turning off hourly checks cancels periodic work. Unit and source choices also apply to the widget.

Three fixed-size native widgets are available: **1×1** (temperature and icon), **2×1** (temperature, icon and conditions), and **2×2** (current conditions, 12-hour temperature graph and range, wind, precipitation and active alert summary). There is no 4×2 option. Launcher cell dimensions vary by device. The 2×2 widget keeps the location, alert indicator, current temperature, conditions and freshness in short cover cells. At the default text scale, 108 dp of height adds the 12-hour trend and range, 144 dp adds wind and precipitation, and 162 dp adds sun times. A short single-row widget replaces the icon or condition with a stale label when needed. All sizes read one atomic saved payload and open Daybreak when tapped. The graph labels its next 12 hours and uses cached hourly temperatures; gaps stay gaps and expired hours drop out. The 2×2 widget always uses the highest and lowest available temperatures on its 12-hour graph, recalculated from unexpired hours on native redraws. Its high and low can differ from the app’s 24-hour values; this is expected. Highs and lows without hourly data and unavailable hourly trends remain labelled as unavailable. Active weather alerts appear in a colour-coded pill beside the location name on the 2×2 widget, showing the highest-priority alert’s title (such as “Wind advisory”); multiple alerts show a count, and expired alerts drop out on native redraws. Environment Canada’s supplied alert colour is preserved, with warning/watch/advisory colours used when an official colour is absent. When precipitation is visible, its label identifies the hour. Android and iOS widgets use a text label for stale data and announce freshness and official alert availability. Missing readings display “—”; expired precipitation hours are never shown as current. Hourly native redraws advance the cached precipitation hour; WorkManager fetches fresh weather. Existing installations keep their original widget, now using the 2×2 content; remove and re-add it to reclaim the old launcher space. Neither the widget nor the app is an emergency warning system.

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

Tests cover real provider fixtures, source routing and fallback, missing data, unit conversion, active/expired alerts, source-specific offline caching, manual refresh, corrupt-cache recovery, unit-change refresh races, DST, city search, and layouts at 320/390/480dp with larger text. Native widget tests cover graph extrema, alert priority and expiry, saved-snapshot updates, pill rendering and unchanged content positions at two widget widths. Widget tests cover metric/imperial snapshots, missing versus zero readings, expired hours, clearing a location, publishing all three providers, and rejecting an old location/unit refresh. Additional tests cover compact square/short windows, simulated camera insets, independent flip state while scrolling, reduced motion, open/close resizing, keyboard-constrained city search, GPS permission denial, approximate fixes, stale-location rejection and picker dismissal during a pending fix. The optional live suite makes actual requests to all three weather services and geocoding. Test fixtures are public responses captured on October 18, 2026.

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
