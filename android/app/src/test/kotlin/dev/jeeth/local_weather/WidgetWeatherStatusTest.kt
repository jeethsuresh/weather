package dev.jeeth.local_weather

import org.json.JSONObject
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

class WidgetWeatherStatusTest {
    private val now = 1_800_000_000_000L

    @Test fun aFreshFetchCanContainOldConditions() {
        val data = JSONObject()
            .put("fetchedAt", now)
            .put("observedAt", now - 10_800_000)
            .put("officialAlertsAvailable", true)
        val status = WidgetWeatherStatus(data, now)
        assertEquals("Old conditions", status.staleLabel)
        assertEquals("Old conditions · fetched just now", status.freshness)
        assertEquals("No active official alerts", status.alertAvailability)
    }

    @Test fun freshnessAndAlertStatusAdvanceDuringNativeRedraw() {
        val data = JSONObject()
            .put("fetchedAt", now)
            .put("observedAt", now)
            .put("officialAlertsAvailable", true)
        assertNull(WidgetWeatherStatus(data, now).staleLabel)
        val status = WidgetWeatherStatus(data, now + 7_200_000)
        assertEquals("Saved forecast", status.staleLabel)
        assertEquals("Saved forecast · fetched 2h ago", status.freshness)
        assertEquals("No active alerts in the saved forecast", status.alertAvailability)
    }

    @Test fun missingAlertCoverageIsNotAnEmptyOfficialFeed() {
        val data = JSONObject().put("fetchedAt", now)
        assertEquals("Official alerts unavailable", WidgetWeatherStatus(data, now).alertAvailability)
        data.put("officialAlertsAvailable", false)
        assertEquals("Official alerts unavailable", WidgetWeatherStatus(data, now).alertAvailability)
    }
}
