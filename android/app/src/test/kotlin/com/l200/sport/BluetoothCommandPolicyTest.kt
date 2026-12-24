package com.l200.sport
import org.junit.Assert.*
import org.junit.Test

class BluetoothCommandPolicyTest {
    @Test fun widgetTapsExpireAndFutureTimesFail() {
        assertTrue(BluetoothCommandPolicy.freshClick(4000, 1000))
        assertFalse(BluetoothCommandPolicy.freshClick(4001, 1000))
        assertFalse(BluetoothCommandPolicy.freshClick(500, 1000))
        assertFalse(BluetoothCommandPolicy.freshClick(1000, 0))
    }
    @Test fun togglesRequireActualReadState() {
        assertEquals("UNLOCK", BluetoothCommandPolicy.resolve("LOCK_TOGGLE", true, null, false))
        assertEquals("LOCK", BluetoothCommandPolicy.resolve("LOCK_TOGGLE", false, null, false))
        assertEquals("HEADLIGHT_OFF", BluetoothCommandPolicy.resolve("LIGHTS_TOGGLE", null, true, false))
        assertThrows(IllegalStateException::class.java) { BluetoothCommandPolicy.resolve("LOCK_TOGGLE", null, null, false) }
        assertThrows(IllegalStateException::class.java) { BluetoothCommandPolicy.resolve("HORN", null, null, false) }
    }
    @Test fun signingMatchesExistingFlutterAndControllerContract() {
        assertEquals("afb00307ab956feade98b98afadbba6ce30ce2ab193ecf80c86142c045a6ef3d",
            BluetoothCommandPolicy.mac("00".repeat(32), "0123456789abcdef0123456789abcdef", "LOCK"))
    }
}
