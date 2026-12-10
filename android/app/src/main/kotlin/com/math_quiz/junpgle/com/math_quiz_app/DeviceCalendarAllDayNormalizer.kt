package com.math_quiz.junpgle.com.math_quiz_app

import java.util.Calendar
import java.util.TimeZone

/**
 * Normalizes Android CalendarContract all-day instance timestamps from UTC
 * midnight bounds into local midnight bounds so downstream presentation views
 * do not split a single-day all-day event across two local dates.
 */
object DeviceCalendarAllDayNormalizer {
    const val ONE_DAY_MS: Long = 24L * 60L * 60L * 1000L
    const val MIN_INSTANT_DURATION_MS: Long = 60_000L

    private val utcTimeZone: TimeZone = TimeZone.getTimeZone("UTC")

    fun expandedQueryWindow(startMs: Long, endMs: Long): Pair<Long, Long> {
        val expandedStart = if (startMs <= Long.MIN_VALUE + ONE_DAY_MS) {
            Long.MIN_VALUE
        } else {
            startMs - ONE_DAY_MS
        }
        val expandedEnd = if (endMs >= Long.MAX_VALUE - ONE_DAY_MS) {
            Long.MAX_VALUE
        } else {
            endMs + ONE_DAY_MS
        }
        return expandedStart to expandedEnd
    }

    fun normalizeEventRange(
        beginMs: Long,
        endMs: Long,
        allDay: Boolean,
        localTimeZone: TimeZone = TimeZone.getDefault()
    ): Pair<Long, Long> {
        if (!allDay) return beginMs to endMs

        val utcStart = Calendar.getInstance(utcTimeZone).apply {
            timeInMillis = beginMs
        }
        val localStart = localMidnight(
            timeZone = localTimeZone,
            year = utcStart.get(Calendar.YEAR),
            month = utcStart.get(Calendar.MONTH),
            dayOfMonth = utcStart.get(Calendar.DAY_OF_MONTH)
        )
        val localStartMs = localStart.timeInMillis

        val utcEnd = Calendar.getInstance(utcTimeZone).apply {
            timeInMillis = endMs
        }
        val hasUtcTimeOfDay = utcEnd.get(Calendar.HOUR_OF_DAY) > 0 ||
            utcEnd.get(Calendar.MINUTE) > 0 ||
            utcEnd.get(Calendar.SECOND) > 0 ||
            utcEnd.get(Calendar.MILLISECOND) > 0

        val localEnd = localMidnight(
            timeZone = localTimeZone,
            year = utcEnd.get(Calendar.YEAR),
            month = utcEnd.get(Calendar.MONTH),
            dayOfMonth = utcEnd.get(Calendar.DAY_OF_MONTH)
        )
        if (hasUtcTimeOfDay) {
            localEnd.add(Calendar.DAY_OF_MONTH, 1)
        }
        if (localEnd.timeInMillis <= localStartMs) {
            localEnd.timeInMillis = localStartMs
            localEnd.add(Calendar.DAY_OF_MONTH, 1)
        }
        return localStartMs to localEnd.timeInMillis
    }

    fun overlapsQueryRange(
        eventStartMs: Long,
        eventEndMs: Long,
        queryStartMs: Long,
        queryEndMs: Long
    ): Boolean {
        val effectiveEndMs = if (eventEndMs > eventStartMs) {
            eventEndMs
        } else {
            eventStartMs + MIN_INSTANT_DURATION_MS
        }
        return effectiveEndMs > queryStartMs && eventStartMs < queryEndMs
    }

    private fun localMidnight(
        timeZone: TimeZone,
        year: Int,
        month: Int,
        dayOfMonth: Int
    ): Calendar = Calendar.getInstance(timeZone).apply {
        clear()
        set(year, month, dayOfMonth, 0, 0, 0)
        set(Calendar.MILLISECOND, 0)
    }
}
