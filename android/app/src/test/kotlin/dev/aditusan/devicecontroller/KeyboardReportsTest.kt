package dev.aditusan.devicecontroller
import org.junit.Assert.*
import org.junit.Test
class KeyboardReportsTest {
    @Test fun typingDoesNotReleaseHeldKeys() {
        val held = byteArrayOf(1,0,4,0,0,0,0,0)
        assertArrayEquals(byteArrayOf(3,0,4,6,0,0,0,0), KeyboardReports.merge(held, HidKeys.Key(6,2)))
        assertArrayEquals(held, KeyboardReports.merge(held, null))
        assertArrayEquals(byteArrayOf(2,0,6,0,0,0,0,0), KeyboardReports.merge(ByteArray(8), HidKeys.Key(6,2)))
    }
    @Test fun uniqueKeysAndRollover() {
        assertArrayEquals(byteArrayOf(1,0,4,0,0,0,0,0), KeyboardReports.merge(byteArrayOf(1,0,4,0,0,0,0,0), HidKeys.Key(4)))
        assertArrayEquals(byteArrayOf(0,0,1,1,1,1,1,1), KeyboardReports.merge(byteArrayOf(0,0,4,5,6,7,8,9), HidKeys.Key(10)))
        assertArrayEquals(byteArrayOf(8,0,1,1,1,1,1,1), KeyboardReports.merge(byteArrayOf(8,0,1,1,1,1,1,1), null))
    }
    @Test fun functionAndDeleteUsages() {
        for (usage in (58..69).toList() + 76) {
            assertEquals(usage.toByte(), KeyboardReports.merge(ByteArray(8), HidKeys.Key(usage))[2])
        }
    }
    @Test fun rejectMalformedHeldReports() {
        for (bytes in listOf(ByteArray(7), byteArrayOf(0,1,0,0,0,0,0,0), byteArrayOf(0,0,1,0,0,0,0,0), byteArrayOf(0,0,-32,0,0,0,0,0))) {
            var rejected = false
            try { KeyboardReports.validate(bytes) } catch (_: IllegalArgumentException) { rejected = true }
            assertTrue(rejected)
        }
    }
    @Test fun consumerReportsContainStandardUsagesNotUiBits() {
        val usages = listOf(0xE2,0xEA,0xE9,0xB6,0xCD,0xB5,0x224,0x221,0x223,0x192,0x19E,0x1A2,0x18A,0x70,0x6F)
        for ((bit, usage) in usages.withIndex()) {
            val packet = ConsumerHid.packet(1 shl bit)
            assertEquals(20, packet.size)
            assertEquals(usage, (packet[0].toInt() and 255) or ((packet[1].toInt() and 255) shl 8))
            assertTrue(packet.drop(2).all { it == 0.toByte() })
        }
        assertArrayEquals(byteArrayOf(0xE9.toByte(),0,0xCD.toByte(),0) + ByteArray(16), ConsumerHid.packet(20))
        assertArrayEquals(byteArrayOf(0x92.toByte(),1) + ByteArray(18), ConsumerHid.packet(512))
        assertArrayEquals(ByteArray(20), ConsumerHid.packet(0))
        for (mask in listOf(-1,32768,65535)) {
            var rejected = false
            try { ConsumerHid.packet(mask) } catch (_: IllegalArgumentException) { rejected = true }
            assertTrue(rejected)
        }
    }
    @Test fun brightnessDoesNotAliasExistingConsumerKeys() {
        val packet=ConsumerHid.packet(24580)
        assertArrayEquals(byteArrayOf(0xE9.toByte(),0,0x70,0,0x6F,0)+ByteArray(14),packet)
        assertEquals(0x70,ConsumerHid.packet(8192)[0].toInt() and 255)
        assertEquals(0x6F,ConsumerHid.packet(16384)[0].toInt() and 255)
        var rejected=false
        try { ConsumerHid.packet(32767) }catch(_:IllegalArgumentException){rejected=true}
        assertTrue(rejected)
    }
}
