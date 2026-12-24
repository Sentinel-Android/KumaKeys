# PC Test controls, based on 0.2.32

See CHANGES-0.2.38.md. Test controls activates local key highlighting on the existing gamepad mapping rows. Stop test returns to editing. No receiver is required.

# Device Controller 0.2.32+34 Windows preview

Keep the pairing saved. After the first successful input connection on this build, try Stop controller, then Enable & reconnect. Also test receiver-side disconnect and reconnect across the discovery timeout. See CHANGES-0.2.32.md.

# Device Controller 0.2.31+33 Windows preview

Test a saved pairing first. Then compare a receiver-side reconnect with a new controller session as described in CHANGES-0.2.31.md.

## Earlier notes

# Device Controller 0.2.30+32 Windows preview

See CHANGES-0.2.30.md for the single-session pairing and reconnect comparison.

## Earlier notes

# Device Controller 0.2.29+31 Windows preview

Use the saved pairing first. Enable the controller and choose Connect on the PC before tapping the saved PC on the phone. Follow CHANGES-0.2.29.md for the retry and diagnostic steps.

## Earlier versions

# 0.2.28+30 Windows Bluetooth preview

Read CHANGES-0.2.28.md for the current test procedure. Reuse the pinned Flutter and Windows toolchain, run the Flutter suite, each C# helper test, the C++ peer protocol test and tools/check_hid_contract.py. Assemble isolated Windows assets, build the runner, then package and verify the MSI. Keep the existing Android package. Physical radio behavior still requires testing.

Historical notes follow.

# 0.2.27+29 Windows Bluetooth preview

Read CHANGES-0.2.27.md for current behavior and the phone test sequence. Build the Windows preview with the paired Flutter SDK and engine, then package the MSI. Run the Flutter tests, C# helper tests in tools/*_test.cs individually with BluetoothKeyboard.cs, the C++ peer protocol test and tools/check_hid_contract.py. Verify the extracted installer against the bundle. A physical radio test is still required. Android 0.2.25 is unchanged.

Historical notes follow.

# 0.2.7 patch acceptance checks

- Install 0.2.7+9 over the previous APK (same development certificate).
- Forget the controller on the receiving phone/PC and pair again once; the media descriptor changed.
- Confirm F1–F12, Print Screen and Calculator. Switch Function keys / Media keys and confirm the common buttons stay available.
- Test volume −/+, mute and previous/play/next with an active receiver media app. Test browser home/back/search in an app that handles those keyboard actions.
- Confirm the Windows shortcut and Additional keys panels are absent.
- Start a quick upward/downward swipe directly on a key; no action should occur. Repeat while stopping a fling. Test a short tap and stationary hold, then Ctrl/Shift/Alt with another key.
- Open Layout & mappings on Android with three-button navigation, in portrait and landscape. Scroll to and edit the final mapping row above the navigation bar.
- With the phone as controller and Windows as receiver, click the paired PC's Connect button. Verify the native state becomes connected, the keyboard works and whether Android's system popup is gone. Repeat when Windows starts the connection first. Capture diagnostics immediately if it still appears. Physical verification is pending.

The following checklist is retained as historical baseline context. Its old keyboard-panel instructions refer to 0.2.6 and earlier, not this patch.

# Device Controller 0.2.6 — PC test checklist

This checklist covers the phone-app features that also need checking in the Windows app. It also separates the **phone → PC receiver warning** from testing the **PC app as the controller/sender**.

Software checks and packaged-file checks do not replace these physical tests. The Windows MSI remains a matching Flutter debug-engine preview. New media keys add Consumer Control report 3; keyboard report 1 and gamepad report 2 retain their formats. If an already paired receiver does not recognize media keys after updating, forget/re-pair that controller on the receiver to refresh its HID information.

## 1. Installation, connection and reconnection

- [ ] Install/upgrade the x64 MSI. Launch and close the app, then launch it again. Existing layouts/mappings should survive the upgrade.
- [ ] Enable the controller. A compatible adapter should advertise; an adapter without BLE peripheral support should show an explanation rather than pretending to connect.
- [ ] Pair from the receiving device’s Bluetooth picker. The PC sender uses Windows’ system Bluetooth name.
- [ ] Check that the app shows the real connected receiver. Type into a harmless text field on the receiver.
- [ ] Disconnect, reconnect, Stop, and enable again. Stopping must end sharing; it must not restart itself.
- [ ] Turn the receiver’s Bluetooth off/on. The app should detect losing the session and should not send old queued input to a new receiver.
- [ ] Confirm only one active receiver gets live input.

## 2. Keyboard/Gamepad tabs

- [ ] The original connection card and page layout remain. Keyboard/Gamepad is below the connection card, never in the app bar. Keyboard shows the normal themed Typing test card; Gamepad shows the controller/profile controls. There is no black full-screen keyboard and no top diagnostics icon.
- [ ] Switch away while a key is held or typing is enabled. It must release input and clear local typing/held state.
- [ ] Return to Keyboard. Old modifiers and text must not be replayed.

## 3. Typing and the control-key refresh glitch

- [ ] Use **Use PC keyboard**. Confirm ordinary text, uppercase, digits and US punctuation reach the receiver.
- [ ] Test Enter, Tab and Backspace. Typed text remains restricted to English (US) ASCII; unsupported characters should show an explanation.
- [ ] Click the on-screen arrows, Esc, Tab, Enter and Backspace repeatedly. These now send press/release reports directly; the connection card must not show a busy bar or refresh per key.
- [ ] Confirm pressing a control key does not reset scroll, replace the typing field or close/reopen the input UI.
- [ ] Expand Special keys and press two media buttons simultaneously. Scroll the normal page; dragging from a pressed key should release it and allow scrolling. Return to the original Keyboard/Gamepad selector.
- [ ] Resize the window while typing. The field/focus should remain usable without overflow.

## 4. Unlocked modifiers and simultaneous keys

The old one-shot locks are removed. **Ctrl, Shift, Alt and Windows are normal holdable keys.** A tap alone presses/releases the modifier; it does not latch for the next key.

- [ ] Hold Ctrl and press C/V/A in a safe text test. Release C while still holding Ctrl: Ctrl should remain held.
- [ ] Hold Shift with an arrow to select text. Release Shift while another key remains down: only Shift should release.
- [ ] Test Alt+Tab and a harmless Windows shortcut such as Win+D on the receiver.
- [ ] Hold multiple modifiers plus a function key. On a touch-capable PC, test multiple on-screen fingers. With a mouse, use physical-keyboard capture for modifiers and click an on-screen key.
- [ ] Test an arrow held at the same time as Tab or Enter. Releasing one must leave the other held.
- [ ] Confirm no Ctrl/Alt/Windows lock indicators remain. Shift should sit next to the other modifiers.
- [ ] Test Pause typing, switching tabs, minimizing/backgrounding and closing the app while holding input. The receiver must not retain stuck keys or media controls.

Physical-keyboard capture is based on app focus; this build does not install a system-wide keyboard hook. If a system shortcut acts on the sender itself, repeat it using the on-screen controls.

The keyboard report supports up to six distinct ordinary keys plus all modifier bits. This is the standard six-key report limit, not a restriction to one on-screen button. Media bits are independent.

## 5. Function and navigation keys

- [ ] Expand **Function keys** inside the typing card and verify every key individually: F1, F2, F3, F4, F5, F6, F7, F8, F9, F10, F11 and F12.
- [ ] Verify a function-key shortcut, then confirm the modifier releases normally.
- [ ] Test **Delete** (forward delete) separately from Backspace.
- [ ] Test Insert, Home, End, Page up/down, Print screen, Space and the quick A/C/V/X/Y/Z keys.
- [ ] The typing card and added sections must use normal page scrolling. You should be able to return to the connection controls and switch tabs.

## 6. Separate special keys — no Fn lock

The **Special keys** section sends standard HID Consumer Control usages. Their final behavior belongs to the receiving OS/application; unsupported hardware/app functions can be ignored by that receiver.

- [ ] Mute, Volume − and Volume +.
- [ ] Previous, Play/pause, Next and Stop.
- [ ] Rewind and Fast forward with an application that supports them.
- [ ] Search, Browser home and Calculator.
- [ ] Brightness −/+ on a receiver/display that supports keyboard brightness controls.
- [ ] Mail and Files when the receiver has associated applications.
- [ ] Try two media keys together, then release one. The remaining held bit should persist.
- [ ] Verify that F keys and special keys are separate controls and never depend on an Fn toggle.

**Windows shortcuts** are explicitly labelled separately: Task view (Win+Tab), Desktop (Win+D), Snip (Win+Shift+S), Voice typing (Win+H), Sound output (Win+Ctrl+V), Project (Win+P), and Context menu. Test on a Windows receiver that supports the relevant function. They are not promised as universal Android shortcuts.

## 7. Controller → Profile → Layout

Repeat these checks for **Main/Eden, Strato and Citra**.

- [ ] Each controller has its own Profile selector. Create a named profile inside Layout & mappings.
- [ ] Create two layouts in that profile. New layout must use source default positions/appearance rather than copying the current edits.
- [ ] Change a keyboard output mapping, a PC input mapping and stick response. Switch between those two layouts: the same profile mappings/response should apply to both.
- [ ] Move or resize a control in one layout. The other layout’s positions/appearance should stay independent.
- [ ] Create another profile. Editing its mappings must not change the first profile.
- [ ] Switch controller, profile and layout, then close/reopen the app. Each remembered selection should restore correctly.
- [ ] Rename profile/layout only through their Edit actions. Check deletion confirmations; the last profile per controller and last layout per profile must be protected.
- [ ] Older saved layouts should migrate without losing mappings or placement. Different legacy mapping sets are retained as different profiles. Before the first new save, native storage retains a pre-migration backup when prior data exists.

## 8. What the Controller output box does

In **Gamepad → Layout & mappings → Mappings**:

| Choice | Expected behavior |
|---|---|
| Gamepad | Touch controls produce generic HID buttons/axes. Physical PC keys use the profile’s PC input mappings. |
| Keyboard mappings | Touch controls produce assigned key usages/modifiers. Physical PC keys forward directly as keyboard input. |

- [ ] Change the box, Save and open the controller again. The receiver’s input behavior must match the chosen mode.
- [ ] Confirm this choice is shared by layouts in that profile, but not by different profiles.
- [ ] Edit the left Keyboard output action and right PC input action for a control and verify their distinct behavior.
- [ ] Capture is unassigned by default for keyboard/PC input: assign it before expecting a key. Strato’s house-shaped button opens the local pause/menu rather than sending receiver Home.

## 9. All three controller surfaces

- [ ] Face buttons, shoulders, triggers, Start/Select, D-pad and available stick/click controls work in each source layout.
- [ ] Test more than one button at once and movement plus a button. Releasing one pointer/key must not release another.
- [ ] Test D-pad cardinal directions, diagonals and neutral.
- [ ] Test both sticks where the source layout supplies them. Optional hidden controls can be enabled in the editor.
- [ ] Citra’s optional ZL/ZR, C-stick and Home are hidden by default. Separate L3/R3/Capture buttons are not part of its source layout.
- [ ] In gamepad output, confirm trigger buttons and trigger axes where supported by the receiver’s input tester.
- [ ] Confirm the receiver supports generic HID controllers. Xbox/XInput emulation is not added by this update.

## 10. Sensitivity and PC direction keys

- [ ] On touch-capable PC input, check sensitivity, dead zone, curve and X/Y inversion.
- [ ] Physical PC direction keys should give full stick deflection regardless of touch sensitivity. Diagonal direction should remain circularly clamped.
- [ ] Keyboard-mapping output uses on/off directional keys rather than analog magnitude.
- [ ] Settings are shared within the selected profile and remain independent between profiles.

## 11. Layout editing and local testing

- [ ] Saved layouts and New remain inside Layout & mappings.
- [ ] Edit layout opens the floating canvas editor. Drag, nudge, Select All, Enabled, scale/opacity, grid and reset work in the appropriate source mode.
- [ ] Test the mode-specific controls/ranges: Eden, Strato and Citra retain their own editor settings.
- [ ] Strato button toggle mode, colors and L/R stick labels work. Toggled input clears when ending a session.
- [ ] Edit layout is available from Test controls and the live controller menu.
- [ ] Collapsing the editor panel allows local preview. Test controls/editor preview must not send live input to the receiver.
- [ ] Save commits the draft. Cancel/discard leaves the saved layout unchanged.

## 12. Fullscreen, resizing and lifecycle

- [ ] Open controller enters borderless fullscreen on Windows. Leaving it restores the original window style/placement.
- [ ] Resize/reflow releases old held input and resumes neutrally, without a rotation-only Resume dialog.
- [ ] A real disconnect or loss of application focus still pauses live controller input.
- [ ] For a portrait-shaped window, Eden and Citra have source defaults. Strato has no source portrait default: Create portrait layout should appear until a custom portrait arrangement is saved.
- [ ] Portrait/landscape geometry remains independent.

## 13. Phone → PC warning (separate from the PC sender app)

- [ ] With the phone as controller and Windows as receiver, connect once and wait at least 30 seconds. Note whether Android still shows “could not connect” while input continues.
- [ ] Phone → phone was reported working without this warning. Do not confuse that case with testing the Windows sender app.
- [ ] App reconnects now guard duplicate HID requests and preserve active HID sessions against duplicate/late callbacks.
- [ ] If the warning persists, use **Copy diagnostics** at the bottom of the main page immediately afterward. Keep its exact wording and when/how the connection was initiated.

**Not claimed fixed:** the Android system popup has not been reproduced here. Other profile broadcasts are logged without interrupting an active HID connection; this is diagnostic evidence, not proof that the popup is gone.

## 14. Android-only changes — not missing Windows features

- Custom per-app Bluetooth device name and restoration of the original radio name when stopping.
- Running Android notification, notification permission/settings link and its Disconnect action, which stops sharing.
- Hiding Android navigation/status bars and display-cutout handling in controller fullscreen.
- Physical phone orientation changes. On Windows, test window resizing instead.

## Deferred to the next version

The user’s reminder is for a **new controller design** and a **broader review/redesign of the mappings page**. The hierarchy and shared profile mappings above are in this update. No mouse/trackpad/cursor-stick mode has been added; that earlier work was feasibility checking only.
