package dev.jeeth.local_weather

import org.json.JSONObject

internal class WidgetWeatherStatus(data: JSONObject, now: Long) {
    private val fetchedAt = data.optLong("fetchedAt")
    private val observedAt = data.optLong("observedAt")
    private val minutes = ((now - fetchedAt) / 60_000).coerceAtLeast(0)
    private val saved = fetchedAt > 0 && now - fetchedAt >= 7_200_000

    val staleLabel = when {
        saved -> "Saved forecast"
        fetchedAt > 0 && observedAt > 0 && now - observedAt >= 10_800_000 -> "Old conditions"
        else -> null
    }

    private val age = when {
        minutes < 1 -> "just now"
        minutes < 60 -> "${minutes}m ago"
        minutes < 1_440 -> "${minutes / 60}h ago"
        else -> "${minutes / 1_440}d ago"
    }

    val freshness: String
        get() = when {
            fetchedAt <= 0 -> "Open Daybreak to load the forecast"
            staleLabel == null -> "Fetched $age"
            else -> "$staleLabel · fetched $age"
        }

    val compactFreshness: String
        get() = when {
            fetchedAt <= 0 -> "Open Daybreak"
            saved -> "Saved · $age"
            staleLabel != null -> staleLabel
            else -> freshness
        }

    val alertAvailability = when {
        !data.optBoolean("officialAlertsAvailable", false) -> "Official alerts unavailable"
        saved -> "No active alerts in the saved forecast"
        else -> "No active official alerts"
    }
}
