# KumaKeys 0.2.47+49

This version updates the Android and Windows editions of Device Controller 0.2.46+48. It keeps the Android package, development signer, Windows installer upgrade family, saved settings and connection protocols.

The launcher and title bar use the KumaKeys logo. System, Light and Dark modes use honey gold accents. On a cold start the app shows the logo and name, then the handwritten aditusan.dev mark. Tap or click to skip. Returning to a running session skips the introduction.

## Settings

- Select the logo or website to open https://kumakeys.aditusan.dev/
- GitHub opens https://github.com/Sentinel-Android/KumaKeys
- Downloads lists Google Play and Microsoft Store with the current device first.
- A long press copies a link. If the operating system cannot open a link, a dialog offers a copy action.
- Select the lower wordmark to open https://aditusan.dev/

The destinations are configured in lib/branding.dart. Google Play uses the existing package ID. Microsoft Store searches by name until a product ID is supplied through the MICROSOFT_STORE_PRODUCT_ID Dart define. Store listings, websites and repositories must exist for the destinations to serve content. This build does not publish them.

## Distribution

Use KumaKeys-Android-0.2.47.apk and KumaKeys-Windows-x64-0.2.47.msi for testing. Android uses a development key. Windows is an unsigned x64 Flutter preview with the debug engine. For Android builds, see [SIGNING.md](SIGNING.md). This repository includes a blank configuration template. Keep all keystores and local credentials private.

---

# Navigation area and controls 0.2.46

Read CHANGES-0.2.46.md. Android navigation styling follows the app mode; switch/checkbox feedback stays on each control on both platforms. Bluetooth compatibility remains based on 0.2.32.

# Settings 0.2.45 — 0.2.38 base

See CHANGES-0.2.45.md. Both apps add Settings with saved System/Light/Dark appearance and licences. Bluetooth and controller behavior remain from 0.2.38.

# PC Test controls, based on 0.2.32

See CHANGES-0.2.38.md. Test controls activates local key highlighting on the existing gamepad mapping rows. Stop test returns to editing. No receiver is required.

# Device Controller 0.2.32+34 Windows preview

See CHANGES-0.2.32.md for saved receiver and multi-report fixes. Keep the existing Android app.

# Device Controller 0.2.31+33 Windows preview

See CHANGES-0.2.31.md for the Windows HID compatibility test. Keep the current phone app.

## Earlier notes

# Device Controller 0.2.30+32 Windows preview

See CHANGES-0.2.30.md for the retry fix and receiver test. Keep the current Android installation.

## Earlier notes

# Device Controller 0.2.29+31 Windows preview

See CHANGES-0.2.29.md for the current Windows Bluetooth test steps. Keep Android 0.2.25 installed. Earlier build notes follow for reference.

## Earlier versions

# Device Controller 0.2.19+21

Adds the paired brightness buttons to the existing Device controls bank on phone and PC. See CHANGES-0.2.19.md for the layout, HID mappings and receiver/display limitations. All 0.2.18 Bluetooth controls and PC-only automatic hardware diagnostics are retained; no new PC hardware test result is claimed. Keep 0.2.18 packages for comparison if needed.

## Controller → Profile → Layout

Each controller has its own named profiles. A profile owns keyboard mappings, PC-to-gamepad mappings, output mode and left/right stick response. Every layout in that profile shares those settings. A layout owns positions, enabled controls, scale/opacity/colors, orientation placement and its source-specific layout options.

Choose Controller and Profile on the main Gamepad page. Layout & mappings contains Profile selection/New/Edit/Delete followed by Saved layouts/New/Edit/Delete. New layout uses fresh source defaults and the current profile’s input settings; New profile starts with its own source defaults. The last profile per controller and last layout per profile are protected.

In Mappings, **Controller output = Gamepad** uses generic gamepad reports; physical PC keys use the PC input mapping. **Keyboard mappings** maps touch controls to key usages/modifiers, while physical PC keys forward directly. Save applies the choice to the profile and all its layouts. The left mapping action edits keyboard output; the right one edits physical PC input. Profile scope is shown explicitly.

Schema 1 files migrate to schema 2. Same-controller layouts with the same old input settings are grouped together; different old mappings/response settings become distinct profiles, preserving each configuration. Existing positions, IDs/names and source settings remain. Native storage retains a pre-migration backup when existing data is first saved. Schema 2 stores the canonical input settings once per profile. Older app versions do not understand the new schema.

## Controller layout editor and lifecycle

Saved layouts, New defaults, explicit rename, fullscreen floating editor, editing from Test controls, local preview and source-specific ranges remain. Editor Save commits a detached draft; cancel does not change the saved layout. Test controls/editor preview sends no live HID reports. Eden/Strato/Citra retain their distinct source artwork and settings.

Strato’s source defaults are landscape-only. Portrait offers Create portrait layout until a custom arrangement is saved. Eden/Citra retain source portrait defaults. Rotation/window reflow releases old input and resumes neutrally without a rotation-only Resume dialog; true disconnects/focus loss still pause live controllers.

Android fullscreen includes the cutout region and hides system navigation. Windows uses borderless fullscreen and restores its previous window placement when leaving the controller.

## Bluetooth identity, notification and reported warning

Android can save a custom controller name while stopped and restores the prior radio name on stop. Windows uses its system Bluetooth name. Android’s running notification includes connection status, tap-to-open and Disconnect; notification permission and a Settings link are supplied. Those notification/name controls are Android-specific.

The user reported an Android system “could not connect” popup when a phone controls a PC, while HID remains connected and usable; phone-to-phone did not show it. This is separate from testing the Windows sender app. The app requests HID only, now guards duplicate reconnects, and ignores duplicate/late callbacks that would overwrite an active HID session. It records relevant HID/audio/ACL profile broadcasts for diagnosis without tearing down working HID for another profile’s failure.

The popup has not been reproduced here and is **not claimed fixed**. Other-profile failure is a hypothesis, not a confirmed diagnosis. Copy diagnostics immediately after a remaining popup and retain its exact wording/connection origin. A normal app cannot legitimately suppress arbitrary system Bluetooth UI.

## Status and next work

Software checks cover the shared UI, controller wiring, profile migration, HID formats and native keyboard merges. Windows still uses a matching Flutter debug engine; physical Windows Bluetooth/installation and the new phone interactions require user testing. New media support adds report 3; existing receivers may need a fresh pairing to discover the changed report map.

See PC_TEST_CHECKLIST.md for the full PC test list. The new controller design and broader mapping-page review/redesign are deferred to the next version (NEXT_VERSION.md). Mouse/trackpad/cursor-stick input was assessed only and is not implemented. No emulator core is included. Corresponding GPL/MPL/font notices and source accompany these previews.

The paired phone Connect action reconciles native HID state and a restored virtual cable before issuing an outbound request. It adopts a connection that Windows has already started, rather than requesting a second link. The reported system popup still requires physical verification. See CHANGES-0.2.7.md and VALIDATION.md for this patch and its validation limits.
