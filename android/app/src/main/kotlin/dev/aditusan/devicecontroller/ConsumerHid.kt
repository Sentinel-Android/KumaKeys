package dev.aditusan.devicecontroller

/** Standard Consumer usage array, independent of keyboard and gamepad globals. */
object ConsumerHid {
    const val REPORT_ID = 3
    const val REPORT_BYTES = 20
    const val MAX_MASK = 32767
    val usages = intArrayOf(0xE2,0xEA,0xE9,0xB6,0xCD,0xB5,0x224,0x221,0x223,0x192,0x19E,0x1A2,0x18A,0x70,0x6F)
    val descriptor = intArrayOf(
        0x05,0x0C,0x09,0x01,0xA1,0x01,0x85,0x03,
        0x15,0x00,0x26,0xFF,0x03,
        0x35,0x00,0x45,0x00,0x55,0x00,0x65,0x00,
        0x19,0x00,0x2A,0xFF,0x03,
        0x75,0x10,0x95,0x0A,0x81,0x00,0xC0
    ).map { it.toByte() }.toByteArray()
    fun packet(mask: Int): ByteArray {
        require(mask in 0..MAX_MASK) { "Invalid consumer keys." }
        require(Integer.bitCount(mask) <= 10) { "Too many simultaneous consumer keys." }
        val packet = ByteArray(REPORT_BYTES)
        var slot = 0
        usages.forEachIndexed { bit, usage ->
            if ((mask and (1 shl bit)) != 0) {
                packet[slot++] = usage.toByte()
                packet[slot++] = (usage ushr 8).toByte()
            }
        }
        return packet
    }
}

object KeyboardReports {
    fun validate(bytes: ByteArray) {
        require(bytes.size == 8 && bytes[1].toInt() == 0) { "Invalid keyboard report." }
        val keys = bytes.drop(2).map { it.toInt() and 255 }
        require(keys.all { it == 0 || it == 1 || it in 4..115 } && (1 !in keys || keys.all { it == 1 })) { "Invalid keyboard usages." }
    }
    fun merge(held: ByteArray, key: HidKeys.Key?): ByteArray {
        validate(held)
        val packet = ByteArray(8)
        packet[0] = ((held[0].toInt() and 255) or (key?.modifier ?: 0)).toByte()
        val keys = held.drop(2).map { it.toInt() and 255 }.filter { it != 0 }.toMutableSet()
        key?.takeIf { it.usage != 0 }?.let { keys.add(it.usage) }
        if (1 in keys || keys.size > 6) for (i in 2..7) packet[i] = 1
        else keys.sorted().forEachIndexed { i, usage -> packet[i + 2] = usage.toByte() }
        return packet
    }
}
