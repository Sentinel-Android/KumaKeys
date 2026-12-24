# Device Controller 0.2.10+12

The PC/phone receiver selector is removed. Every receiver gets the mappings that were previously called PC mode, matching the user's observed Dell keyboard behavior. No receiver detection or OnePlus-specific alternate mappings are included.

Lock uses Win/Meta+L, Recent apps uses Win/Meta+Tab, and Device home uses Win/Meta+D. Browser home, Calculator, volume and playback retain their existing Consumer usages. The user confirmed the remaining differences are OnePlus behavior and asked for the same reports on all devices.

Device controls retains the photographed F1–F12 action order: Mute, Volume −, Volume +, Browser home, Previous, Play / pause, Next, Back, Lock, Recent apps, Device home, Search. Print Screen and Calculator remain inside Device controls below those actions. Function keys contains only F1–F12. Windows/Ctrl/Shift/Alt remain; Mail and standalone Delete remain removed.

The HID report descriptors and media transport are identical to 0.2.9. Existing pairing can be reused. This update changes the sender UI and removes the alternate phone routing; it does not add a receiver companion or change receiver-side OS policies.
