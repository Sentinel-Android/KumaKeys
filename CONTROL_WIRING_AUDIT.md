# Controller wiring audit — 0.2.6+8

The six matrix tests in test/control_wiring_test.dart cover Main/Eden, Strato and Citra in keyboard and gamepad output, in both orientations. They use the actual ControllerPlayScreen, pointer-widget callbacks, physical key events, ReportPump and inputState method-channel calls. Edited mappings are serialized and decoded before checking. Hidden optional source controls are enabled to check their wiring. They verify each report ID, session, press, release, button bit, D-pad direction, stick axis, Strato stick-click callback and PC mapping; neutral reports follow release.

This confirms the software path to the native bridge. It does not confirm over-the-air delivery or how each receiver OS/game interprets generic HID controls. Android/Windows descriptor parity is independently parsed by tools/check_hid_contract.py. The descriptor is unchanged in this update.

## Default mappings

Numbers are USB HID keyboard usages, not characters or platform key codes. These defaults are configurable. Keyboard output forwards physical PC keys directly; PC input mappings below apply when using gamepad output.

| Action | Main/Eden & Strato keyboard HID usage | Citra keyboard HID usage | PC input HID usage | Gamepad output |
|---|---:|---:|---:|---|
| capture | Unassigned | Unassigned | Unassigned | Button 16 |
| south | 27 | 22 | 13 | Button 1 |
| east | 6 | 4 | 14 | Button 2 |
| west | 29 | 27 | 24 | Button 4 |
| north | 25 | 29 | 12 | Button 5 |
| l1 | 20 | 20 | 20 | Button 7 |
| r1 | 8 | 26 | 8 | Button 8 |
| l2 | 21 | 30 | 30 | Button 9 + trigger axis |
| r2 | 23 | 31 | 32 | Button 10 + trigger axis |
| select | 17 | 17 | 43 | Button 11 |
| start | 16 | 16 | 44 | Button 12 |
| home | 41 | 5 | 41 | Button 13 |
| l3 | 9 | 9 | 6 | Button 14 |
| r3 | 10 | 10 | 25 | Button 15 |
| up | 82 | 23 | 23 | D-pad north |
| down | 81 | 10 | 10 | D-pad south |
| left | 80 | 9 | 9 | D-pad west |
| right | 79 | 11 | 11 | D-pad east |
| leftUp | 26 | 82 | 26 | Left stick up |
| leftDown | 22 | 81 | 22 | Left stick down |
| leftLeft | 4 | 80 | 4 | Left stick left |
| leftRight | 7 | 79 | 7 | Left stick right |
| rightUp | 12 | 12 | 82 | Right stick up |
| rightDown | 14 | 14 | 81 | Right stick down |
| rightLeft | 13 | 13 | 80 | Right stick left |
| rightRight | 15 | 15 | 79 | Right stick right |

## Layout-specific behavior

- Main/Eden: face buttons, shoulders/triggers, plus/minus, D-pad, both sticks, L3/R3. Home and Capture are hidden by source default; the editor can expose them.
- Strato: individual direction buttons, face buttons, shoulders/triggers, plus/minus, both sticks and optional L3/R3. Stick double-tap invokes click input in the current implementation. The central house-shaped button opens the local pause/menu; it is not a receiver Home key. It releases the live input session.
- Citra: face buttons, L/R, Start/Select, D-pad and main circle pad. ZL/ZR, C-stick and Home are hidden by source default but can be enabled. Separate L3/R3/Capture controls are not part of this source layout; PC mappings remain available.
- Capture is intentionally unassigned in the default keyboard/PC maps. Assign it in Mappings before expecting keyboard output. Its gamepad report bit is connected.
- PC direction keys produce full radial stick deflection. Touch sticks retain sensitivity, dead-zone, curve and inversion settings. Keyboard directions remain on/off.

## UI and notification checks

Keyboard and Gamepad now select different panels. Leaving Keyboard clears typing, modifiers, focus and queued-generation state and requests neutral input. Controller output is configured and saved in Layout & mappings → Mappings, preserving keyboard-mapped gamepad layouts.

Android's existing foreground notification lacked POST_NOTIFICATIONS declaration/request. The update adds it, a running title, connection/receiver status, tap-to-open and Disconnect. Disconnect ends sharing, neutralizes input, tears down HID and restores the prior radio name; it removes the notification. A stale notification action does not start HID. Blocked notifications expose a Settings link. Android notification behavior must still be verified on a phone.


## 0.2.6 additions

Mappings/output/stick response are now owned by the selected input profile, with several layouts per profile. The hierarchy is Controller → Profile → Layout. See README.md and profile_hierarchy_test.dart for migration and membership checks. The defaults table above still describes a fresh source controller profile. Keyboard workspace keys are separate from the emulator overlay mappings.

Consumer Control report 3 adds a two-byte, 16-bit variable bitmap. Its ordered usages are mute, volume down/up, previous, play/pause, next, stop, search, browser home, calculator, brightness down/up, mail, files, rewind and fast forward. tools/check_hid_contract.py compares native descriptors and all UI bit assignments. Keyboard report 1 (8 bytes) and gamepad report 2 (13 bytes) keep their existing layouts.
