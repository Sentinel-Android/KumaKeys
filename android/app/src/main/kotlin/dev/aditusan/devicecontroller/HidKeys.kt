package dev.aditusan.devicecontroller

/** US HID keyboard usages, shared in meaning with windows/runner/hid_keys.h. */
object HidKeys {
    data class Key(val usage: Int, val modifier: Int = 0)
    fun fromChar(c: Char): Key? = when {
        c in 'a'..'z' -> Key(c.code - 'a'.code + 4)
        c in 'A'..'Z' -> Key(c.code - 'A'.code + 4, 2)
        c in '1'..'9' -> Key(c.code - '1'.code + 30)
        c == '0' -> Key(39)
        c == '\n' || c == '\r' -> Key(40)
        c == '\t' -> Key(43)
        c == ' ' -> Key(44)
        else -> {
            val plain = "-=[]\\;'`,./"
            val shifted = "_+{}|:\"~<>?"
            val usages = intArrayOf(45,46,47,48,49,51,52,53,54,55,56)
            val index = plain.indexOf(c)
            val upper = shifted.indexOf(c)
            val digit = "!@#\$%^&*()".indexOf(c)
            when {
                index >= 0 -> Key(usages[index])
                upper >= 0 -> Key(usages[upper], 2)
                digit >= 0 -> Key(if (digit == 9) 39 else 30 + digit, 2)
                else -> null
            }
        }
    }
    val descriptor: ByteArray = intArrayOf(
        0x05,0x01,0x09,0x06,0xA1,0x01,0x85,0x01,
        0x05,0x07,0x19,0xE0,0x29,0xE7,0x15,0x00,0x25,0x01,
        0x75,0x01,0x95,0x08,0x81,0x02,
        0x95,0x01,0x75,0x08,0x81,0x01,
        0x95,0x05,0x75,0x01,0x05,0x08,0x19,0x01,0x29,0x05,0x91,0x02,
        0x95,0x01,0x75,0x03,0x91,0x01,
        0x95,0x06,0x75,0x08,0x15,0x00,0x25,0x73,
        0x05,0x07,0x19,0x00,0x29,0x73,0x81,0x00,0xC0
    ).map { it.toByte() }.toByteArray()
}
