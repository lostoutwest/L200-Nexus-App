package com.l200.sport

/** Each setup phase replaces the preceding timeout; old callbacks cannot abort a new phase. */
class BluetoothConnectionWindow {
    enum class Stage(val timeoutMs: Long) { CONNECTING(15000), PAIRING(60000), SETUP(20000) }
    private var ticket = 0L
    fun begin(stage: Stage): Long { require(stage.timeoutMs > 0); return ++ticket }
    fun current(value: Long) = value == ticket
    fun cancel() { ticket++ }
}
