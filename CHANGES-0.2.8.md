# Device Controller 0.2.8+10

Windows modifier restored. Media keys is renamed Device controls.

Dell row order: Volume −, Volume +, Mute, Device home, Previous, Play / pause, Next, Back, Lock, Recent apps, Mail, Search. Print Screen and Calculator follow inside Device controls. Function keys contains only F1–F12; Delete remains removed.

Home uses Consumer AC Home (0x223; Android HOME), Lock uses 0x19e, Recent apps uses 0x1a2 (Android APP_SWITCH), Mail uses 0x18a. These are receiver-side commands. Receiver support needs physical testing; this build verifies the emitted HID values and UI ordering. No receiver companion is added. The report descriptor is unchanged from 0.2.7, with up to ten simultaneous Consumer usages; the additional commands fit its existing range.

Validation: Flutter analysis clean; 59 Flutter tests pass. Android/Windows descriptors and Consumer encoder maps match. Native encoders include all thirteen supported usages. Existing scroll, key cancellation and navigation safe-area regressions remain covered.
