package com.l200.sport
import org.junit.Assert.*
import org.junit.Test

class BluetoothReconnectPolicyTest {
    @Test fun firstScanAndReturnAfterAbsenceAreImmediate() {
        val policy = BluetoothReconnectPolicy()
        assertEquals(0L, policy.delayBeforeScan(1000L))
        policy.scanStarted(1000L)
        assertEquals(0L, policy.delayBeforeScan(60000L))
    }
    @Test fun repeatedScanStartsAreRateLimited() {
        val policy = BluetoothReconnectPolicy()
        policy.scanStarted(1000L)
        assertEquals(5500L, policy.delayBeforeScan(2000L))
        assertEquals(0L, policy.delayBeforeScan(7500L))
    }
    @Test fun connectionFailureRetryIsBounded() {
        val policy = BluetoothReconnectPolicy()
        assertEquals(750L, policy.retryDelay(1))
        assertEquals(1500L, policy.retryDelay(2))
        assertEquals(6000L, policy.retryDelay(100))
    }
}
