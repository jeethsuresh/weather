package dev.jeeth.local_weather

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.content.Context
import android.content.Intent
import android.content.SharedPreferences
import android.graphics.Color
import android.os.Bundle
import android.view.View
import android.widget.RemoteViews
import es.antonborri.home_widget.HomeWidgetProvider
import org.json.JSONObject

// Keep the original receiver name so installed widgets survive an app update.
class WeatherWidgetProvider : CachedWeatherWidget(R.layout.weather_widget, true)
class TemperatureWidgetProvider : CachedWeatherWidget(R.layout.weather_widget_temperature)
class SummaryWidgetProvider : CachedWeatherWidget(R.layout.weather_widget_summary)

/** Every size reads the same local snapshot. Only WorkManager fetches weather. */
abstract class CachedWeatherWidget(
    private val layout: Int,
    private val details: Boolean = false,
) : HomeWidgetProvider() {
    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray,
                          widgetData: SharedPreferences) {
        val data = try { JSONObject(widgetData.getString("weather", "{}") ?: "{}") }
                   catch (_: Exception) { JSONObject() }
        val now = System.currentTimeMillis()
        val status = WidgetWeatherStatus(data, now)
        val stale = status.staleLabel != null
        val temperature = data.optString("temperature", "—")
        val summary = data.optString("summary", "Tap to set up")
        val hours = data.optJSONArray("hours")
        // Advance the next-hour chance during native redraws, even when offline.
        // Never substitute a distant hour or a missing probability with zero.
        val nextHour = (0 until (hours?.length() ?: 0))
            .mapNotNull { hours?.optJSONObject(it) }
            .filter { it.optLong("timestamp") > now - 1800000 &&
                it.optLong("timestamp") <= now + 5400000 }
            .minByOrNull { it.optLong("timestamp") }
        val rain = if (nextHour == null || nextHour.isNull("rain")) "—"
                   else nextHour.optString("rain", "—")
        val rainLabel = if (nextHour == null) "Precip · next hr"
                        else "Precip · ${nextHour.optString("time")}"
        val trend = if (details) TemperatureGraph.points(hours, now) else emptyList()
        val high = TemperatureGraph.high(trend)
        val low = TemperatureGraph.low(trend)
        val graph = if (details) TemperatureGraph.draw(trend, stale, data.optString("unit") == "F") else null
        val advisory = WidgetAdvisories.badge(data.optJSONArray("alerts"), now)
        val sky = WidgetSky.background(data, now, layout == R.layout.weather_widget_summary)
        val clearNight = WidgetSky.clearNight(data, now)
        val moon = if (clearNight) WidgetSky.moon(now, data.optDouble("latitude", 0.0) < 0) else null
        for (id in ids) {
            val options = manager.getAppWidgetOptions(id)
            val views = RemoteViews(context.packageName, layout)
            views.setImageViewBitmap(R.id.sky_background, sky)
            views.setTextViewText(R.id.temperature, temperature)
            views.setTextColor(R.id.temperature, Color.parseColor(if (stale) "#FFD29C" else "#FFFFFF"))
            views.setImageViewResource(R.id.weather_icon, icon(data.optString("kind")))
            if (moon != null) views.setImageViewBitmap(R.id.weather_icon, moon)
            if (layout != R.layout.weather_widget_temperature) {
                views.setTextViewText(R.id.condition, summary)
            }
            if (details) {
                views.setTextViewText(R.id.sky_details, WidgetSky.times(data, now))
                views.setContentDescription(R.id.sky_details, WidgetSky.times(data, now).replace("↑", "Sunrise").replace("↓", "Sunset"))
                val wide = options.getInt(AppWidgetManager.OPTION_APPWIDGET_MIN_WIDTH) >= 180
                views.setTextViewText(R.id.daily_high, if (wide) "High $high" else "↑$high")
                views.setTextViewText(R.id.daily_low, if (wide) "Low $low" else "↓$low")
                views.setImageViewBitmap(R.id.temperature_graph, graph)
                views.setViewVisibility(R.id.temperature_graph, if (trend.size < 2) View.GONE else View.VISIBLE)
                val showRange = if (trend.isEmpty()) View.GONE else View.VISIBLE
                views.setViewVisibility(R.id.daily_high, showRange)
                views.setViewVisibility(R.id.daily_low, showRange)
                views.setTextViewText(R.id.graph_time, when {
                    trend.isEmpty() -> "No hourly data"
                    wide -> "Next 12h"
                    else -> "12h"
                })
                views.setTextViewText(R.id.place, data.optString("place", "Daybreak"))
                views.setTextViewText(R.id.wind, data.optString("wind", "—"))
                views.setTextViewText(R.id.precipitation, rain)
                views.setTextViewText(R.id.precipitation_label, rainLabel.replace(" · ", " "))
                views.setTextViewText(R.id.updated, status.compactFreshness)
                views.setTextColor(R.id.updated, Color.parseColor(if (stale) "#FFD29C" else "#BCD4E9"))
            }
            if (!details) {
                views.setViewVisibility(R.id.widget_freshness, if (stale) View.VISIBLE else View.GONE)
                val tiny = layout == R.layout.weather_widget_temperature
                // On a single short row keep the temperature and a legible stale
                // label. Restore the icon/condition when space or fresh data returns.
                val tight = options.getInt(AppWidgetManager.OPTION_APPWIDGET_MIN_HEIGHT) < 56
                views.setViewVisibility(if (tiny) R.id.weather_icon else R.id.condition,
                    if (stale && tight) View.GONE else View.VISIBLE)
                val label = if (tiny) {
                    status.staleLabel?.substringBefore(' ')
                } else status.staleLabel
                views.setTextViewText(R.id.widget_freshness, label.orEmpty())
            }
            val description = buildString {
                append("${data.optString("place", "Daybreak")}, ")
                if (temperature != "—") append("${temperature.removeSuffix("°")} degrees ${data.optString("unit")}, ")
                append("$summary. ")
                if (clearNight) append("${WidgetSky.phaseName(WidgetSky.phase(now))}, approximate moon phase. ")
                append(WidgetSky.times(data, now).replace("↑", "Sunrise").replace("↓", "Sunset") + ". ")
                append("${advisory?.description ?: status.alertAvailability}. ")
                if (details) {
                    if (trend.isEmpty()) append("Hourly data unavailable. ")
                    else append("Next 12 hours: high $high, low $low. ")
                    if (trend.size >= 2) append("Hourly temperature trend: ${trend.first().temperature} at ${trend.first().label} to ${trend.last().temperature} at ${trend.last().label}. ")
                }
                if (details) append("Wind ${data.optString("wind", "not reported")}. $rainLabel, $rain chance. ")
                append("${status.freshness}. ")
                append("${data.optString("source", "Daybreak")}. Tap to open Daybreak.")
            }
            views.setContentDescription(R.id.widget_root, description)
            val launch = Intent(context, MainActivity::class.java)
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP)
            val click = PendingIntent.getActivity(context, id, launch,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
            views.setOnClickPendingIntent(R.id.widget_root, click)
            manager.updateAppWidget(id, if (details) WidgetAdvisories.render(
                context, views, advisory, data.optString("place", "Daybreak"),
                options,
            ) else views)
        }
    }

    override fun onAppWidgetOptionsChanged(context: Context, manager: AppWidgetManager,
                                           id: Int, newOptions: Bundle) {
        super.onAppWidgetOptionsChanged(context, manager, id, newOptions)
        onUpdate(context, manager, intArrayOf(id))
    }

    private fun icon(kind: String) = when (kind) {
        "sun" -> R.drawable.widget_sun
        "partly" -> R.drawable.widget_partly
        "cloud" -> R.drawable.widget_cloud
        "rain" -> R.drawable.widget_rain
        "storm" -> R.drawable.widget_storm
        "snow" -> R.drawable.widget_snow
        "fog" -> R.drawable.widget_fog
        else -> R.drawable.widget_unknown
    }
}
