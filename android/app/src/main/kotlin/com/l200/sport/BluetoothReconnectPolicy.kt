package com.l200.sport

/** Keep discovery active while away and avoid Android's scan-start throttling on errors. */
class BluetoothReconnectPolicy {
    private var lastStart: Long? = null
    fun scanStarted(now: Long) { lastStart = now }
    fun delayBeforeScan(now: Long): Long = lastStart?.let {
        (6500L - (now - it)).coerceAtLeast(0L)
    } ?: 0L
    fun retryDelay(failures: Int): Long =
        (750L shl (failures - 1).coerceIn(0, 3)).coerceAtMost(6000L)
}
