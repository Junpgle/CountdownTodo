package com.math_quiz.junpgle.com.math_quiz_app

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import java.util.Calendar
import java.util.TimeZone

class DeviceCalendarAllDayNormalizerTest {

    private fun ms(
        timeZoneId: String,
        year: Int,
        month: Int,
        day: Int,
        hour: Int = 0,
        minute: Int = 0,
        second: Int = 0
    ): Long = Calendar.getInstance(TimeZone.getTimeZone(timeZoneId)).apply {
        clear()
        set(year, month - 1, day, hour, minute, second)
        set(Calendar.MILLISECOND, 0)
    }.timeInMillis

    @Test
    fun singleDayAllDayEventInUtcPlus8NormalizesToSingleLocalDay() {
        val shanghai = TimeZone.getTimeZone("Asia/Shanghai")
        val utcBegin = ms("UTC", 2026, 12, 10)
        val utcEnd = ms("UTC", 2026, 12, 11)

        val (startMs, endMs) = DeviceCalendarAllDayNormalizer.normalizeEventRange(
            beginMs = utcBegin,
            endMs = utcEnd,
            allDay = true,
            localTimeZone = shanghai
        )

        val dec9Start = ms("Asia/Shanghai", 2026, 12, 9)
        val dec10Start = ms("Asia/Shanghai", 2026, 12, 10)
        val dec11Start = ms("Asia/Shanghai", 2026, 12, 11)
        val dec12Start = ms("Asia/Shanghai", 2026, 12, 12)

        assertEquals(dec10Start, startMs)
        assertEquals(dec11Start, endMs)
        assertFalse(DeviceCalendarAllDayNormalizer.overlapsQueryRange(startMs, endMs, dec9Start, dec10Start))
        assertTrue(DeviceCalendarAllDayNormalizer.overlapsQueryRange(startMs, endMs, dec10Start, dec11Start))
        assertFalse(DeviceCalendarAllDayNormalizer.overlapsQueryRange(startMs, endMs, dec11Start, dec12Start))
    }

    @Test
    fun multiDayAllDayEventInUtcPlus8NormalizesToExactLocalSpan() {
        val shanghai = TimeZone.getTimeZone("Asia/Shanghai")
        val utcBegin = ms("UTC", 2026, 12, 10)
        val utcEnd = ms("UTC", 2026, 12, 13)

        val (startMs, endMs) = DeviceCalendarAllDayNormalizer.normalizeEventRange(
            beginMs = utcBegin,
            endMs = utcEnd,
            allDay = true,
            localTimeZone = shanghai
        )

        assertEquals(ms("Asia/Shanghai", 2026, 12, 10), startMs)
        assertEquals(ms("Asia/Shanghai", 2026, 12, 13), endMs)
    }

    @Test
    fun springDstSingleDayAllDayEventNormalizesToLocalMidnights() {
        val newYork = TimeZone.getTimeZone("America/New_York")
        val utcBegin = ms("UTC", 2026, 3, 8)
        val utcEnd = ms("UTC", 2026, 3, 9)

        val (startMs, endMs) = DeviceCalendarAllDayNormalizer.normalizeEventRange(
            beginMs = utcBegin,
            endMs = utcEnd,
            allDay = true,
            localTimeZone = newYork
        )

        assertEquals(ms("America/New_York", 2026, 3, 8), startMs)
        assertEquals(ms("America/New_York", 2026, 3, 9), endMs)
    }

    @Test
    fun inclusiveEndOrZeroDurationAllDayEventSpansOneLocalDay() {
        val shanghai = TimeZone.getTimeZone("Asia/Shanghai")
        val expectedStart = ms("Asia/Shanghai", 2026, 12, 10)
        val expectedEnd = ms("Asia/Shanghai", 2026, 12, 11)

        val inclusiveRange = DeviceCalendarAllDayNormalizer.normalizeEventRange(
            beginMs = ms("UTC", 2026, 12, 10),
            endMs = ms("UTC", 2026, 12, 10, hour = 23, minute = 59, second = 59),
            allDay = true,
            localTimeZone = shanghai
        )
        assertEquals(expectedStart to expectedEnd, inclusiveRange)

        val zeroDurationRange = DeviceCalendarAllDayNormalizer.normalizeEventRange(
            beginMs = ms("UTC", 2026, 12, 10),
            endMs = ms("UTC", 2026, 12, 10),
            allDay = true,
            localTimeZone = shanghai
        )
        assertEquals(expectedStart to expectedEnd, zeroDurationRange)
    }

    @Test
    fun timedEventsAreUnchangedAndZeroDurationMatchesQuery() {
        val shanghai = TimeZone.getTimeZone("Asia/Shanghai")
        val begin = ms("Asia/Shanghai", 2026, 12, 10, hour = 9)
        val end = ms("Asia/Shanghai", 2026, 12, 10, hour = 10, minute = 30)

        val unchanged = DeviceCalendarAllDayNormalizer.normalizeEventRange(
            beginMs = begin,
            endMs = end,
            allDay = false,
            localTimeZone = shanghai
        )
        assertEquals(begin to end, unchanged)

        assertTrue(
            DeviceCalendarAllDayNormalizer.overlapsQueryRange(
                eventStartMs = begin,
                eventEndMs = begin,
                queryStartMs = ms("Asia/Shanghai", 2026, 12, 10),
                queryEndMs = ms("Asia/Shanghai", 2026, 12, 11)
            )
        )
    }

    @Test
    fun expandedQueryWindowCapturesEarlyLocalWindowForUtcAllDayEventsAndExcludesPriorDay() {
        val shanghai = TimeZone.getTimeZone("Asia/Shanghai")
        val queryStart = ms("Asia/Shanghai", 2026, 12, 10, hour = 0)
        val queryEnd = ms("Asia/Shanghai", 2026, 12, 10, hour = 6)

        val (expandedStart, expandedEnd) = DeviceCalendarAllDayNormalizer.expandedQueryWindow(
            queryStart,
            queryEnd
        )

        val dec10UtcStart = ms("UTC", 2026, 12, 10)
        val dec10UtcEnd = ms("UTC", 2026, 12, 11)
        assertTrue(dec10UtcEnd > expandedStart && dec10UtcStart < expandedEnd)

        val (dec10LocalStart, dec10LocalEnd) = DeviceCalendarAllDayNormalizer.normalizeEventRange(
            beginMs = dec10UtcStart,
            endMs = dec10UtcEnd,
            allDay = true,
            localTimeZone = shanghai
        )
        assertTrue(
            DeviceCalendarAllDayNormalizer.overlapsQueryRange(
                dec10LocalStart,
                dec10LocalEnd,
                queryStart,
                queryEnd
            )
        )

        val (dec9LocalStart, dec9LocalEnd) = DeviceCalendarAllDayNormalizer.normalizeEventRange(
            beginMs = ms("UTC", 2026, 12, 9),
            endMs = ms("UTC", 2026, 12, 10),
            allDay = true,
            localTimeZone = shanghai
        )
        assertFalse(
            DeviceCalendarAllDayNormalizer.overlapsQueryRange(
                dec9LocalStart,
                dec9LocalEnd,
                queryStart,
                queryEnd
            )
        )
    }
}
