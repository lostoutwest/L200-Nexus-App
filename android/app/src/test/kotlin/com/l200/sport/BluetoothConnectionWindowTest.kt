package com.l200.sport
import org.junit.Assert.*
import org.junit.Test

class BluetoothConnectionWindowTest {
    @Test fun pairingIsNotCutShortByConnectTimeout() {
        val window = BluetoothConnectionWindow()
        val connect = window.begin(BluetoothConnectionWindow.Stage.CONNECTING)
        val pairing = window.begin(BluetoothConnectionWindow.Stage.PAIRING)
        assertFalse(window.current(connect))
        assertTrue(window.current(pairing))
        assertEquals(60000L, BluetoothConnectionWindow.Stage.PAIRING.timeoutMs)
        val setup = window.begin(BluetoothConnectionWindow.Stage.SETUP)
        assertFalse(window.current(pairing))
        assertTrue(window.current(setup))
    }
    @Test fun retryInvalidatesAllEarlierTimeouts() {
        val window = BluetoothConnectionWindow()
        val first = window.begin(BluetoothConnectionWindow.Stage.SETUP)
        window.cancel()
        assertFalse(window.current(first))
        val next = window.begin(BluetoothConnectionWindow.Stage.CONNECTING)
        assertFalse(window.current(first))
        assertTrue(window.current(next))
    }
}
