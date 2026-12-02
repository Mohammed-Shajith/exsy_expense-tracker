package com.shajith.exsy

import com.shajith.exsy.AfterPinWatcher.Marker
import com.shajith.exsy.PaymentScreens.Kind
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotEquals
import org.junit.Assert.assertNull
import org.junit.Test

class AfterPinWatcherTest {
    private val t0 = 1_793_000_000_000L

    @Test
    fun nothingIsMarkedWithoutAPinScreenFirst() {
        val watcher = AfterPinWatcher()
        assertNull(watcher.onScreen(null, blank = true, now = t0))
        assertNull(watcher.onScreen(Kind.CHAT, blank = false, now = t0))
        assertNull(watcher.recheckAt())
    }

    // testing 05, 1 Nov 2026: PIN at 00:20:32, GPay hidden from 00:20:34
    // (the tick, then the receipt) until 00:20:48.
    @Test
    fun gpayStayingHiddenAfterThePinIsTheSuccessScreen() {
        val watcher = AfterPinWatcher()
        assertNull(watcher.onScreen(Kind.PIN, blank = false, now = t0))
        assertNull(watcher.onScreen(null, blank = true, now = t0 + 2_000))
        assertEquals(t0 + 5_000, watcher.recheckAt())
        assertEquals(Marker.HIDDEN, watcher.onScreen(null, blank = true, now = t0 + 5_100))
        // Marked once; reads of the same receipt add nothing.
        assertNull(watcher.onScreen(null, blank = true, now = t0 + 9_000))
        assertNull(watcher.recheckAt())
    }

    // testing 06, 1 Nov 2026: backed out of the PIN screen; GPay hidden
    // from 00:21:05.2 to 00:21:06.8, then its own screen again.
    @Test
    fun aMomentaryBlankAfterBackingOutIsNotSuccess() {
        val watcher = AfterPinWatcher()
        watcher.onScreen(Kind.PIN, blank = false, now = t0)
        assertNull(watcher.onScreen(null, blank = true, now = t0 + 2_900))
        assertEquals(Marker.OTHER, watcher.onScreen(null, blank = false, now = t0 + 4_600))
        assertNull(watcher.recheckAt())
        // A later blank starts its own count.
        assertNull(watcher.onScreen(null, blank = true, now = t0 + 6_000))
        assertNull(watcher.onScreen(null, blank = true, now = t0 + 8_000))
        assertEquals(Marker.HIDDEN, watcher.onScreen(null, blank = true, now = t0 + 9_100))
    }

    @Test
    fun anyOtherScreenAfterThePinIsMarkedOther() {
        val watcher = AfterPinWatcher()
        watcher.onScreen(Kind.PIN, blank = false, now = t0)
        assertEquals(Marker.OTHER, watcher.onScreen(null, blank = false, now = t0 + 3_000))
        assertEquals(Marker.OTHER, watcher.onScreen(Kind.CHAT, blank = false, now = t0 + 5_000))
    }

    @Test
    fun failureAndReadableReceiptScreensSpeakForThemselves() {
        val watcher = AfterPinWatcher()
        watcher.onScreen(Kind.PIN, blank = false, now = t0)
        assertNull(watcher.onScreen(Kind.FAILED, blank = false, now = t0 + 5_000))
        assertNull(watcher.onScreen(Kind.RECEIPT, blank = false, now = t0 + 6_000))
    }

    @Test
    fun screensLongAfterThePinAreNotMarked() {
        val watcher = AfterPinWatcher()
        watcher.onScreen(Kind.PIN, blank = false, now = t0)
        val late = t0 + AfterPinWatcher.WATCH_MILLIS + 1
        assertNull(watcher.onScreen(null, blank = true, now = late))
        assertNull(watcher.onScreen(null, blank = true, now = late + 4_000))
    }

    @Test
    fun aPinSeenBeforeARestartStillCounts() {
        // The reader was killed and restarted between the PIN and the
        // success screen; the PIN's time was kept.
        val watcher = AfterPinWatcher(lastPinAt = t0)
        assertNull(watcher.onScreen(null, blank = true, now = t0 + 9_000))
        assertEquals(Marker.HIDDEN, watcher.onScreen(null, blank = true, now = t0 + 12_000))
    }

    @Test
    fun onePinScreenIsOneSessionHoweverOftenItRedraws() {
        val watcher = AfterPinWatcher()
        watcher.onScreen(Kind.PIN, blank = false, now = t0)
        watcher.onScreen(Kind.PIN, blank = false, now = t0 + 400)
        watcher.onScreen(Kind.PIN, blank = false, now = t0 + 800)
        assertEquals(t0, watcher.pinSessionStart)
    }

    @Test
    fun aPinScreenShownAgainIsANewSession() {
        // testing 05 then 06: the same ₹1 to the same person, 30 s apart.
        val watcher = AfterPinWatcher()
        watcher.onScreen(Kind.PIN, blank = false, now = t0)
        val first = watcher.pinSessionStart
        watcher.onScreen(Kind.CHAT, blank = false, now = t0 + 17_000)
        watcher.onScreen(Kind.PIN, blank = false, now = t0 + 30_000)
        assertNotEquals(first, watcher.pinSessionStart)
        assertEquals(t0 + 30_000, watcher.pinSessionStart)
    }
}
