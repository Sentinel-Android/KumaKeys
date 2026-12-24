# Device Controller third-party notices

Device Controller 0.2.5 is distributed under GPL-3.0-or-later. See LICENSE and the corresponding source ZIP supplied with each build. Preserve copyright and license notices in modified copies.

The controller directly reuses Eden's original vector artwork, stock portrait/landscape coordinates, aspect ratios, visibility and control scales. The Original (un-tinted) Eden palette is used. Android XML drawables are rendered to transparent PNGs for Flutter by tools/import_eden_overlay.py, preserving paths, gradients and alpha. These are original Eden artwork, not recreated Material buttons. Original reference files are retained in third_party/eden with their original headers:

- InputOverlayDrawableJoystick.kt — Copyright 2025 Eden Emulator Project; GPL-3.0-or-later.
- InputOverlay.kt — Copyright 2026 Eden Emulator Project and the additional contributors identified in that file; GPL-3.0-or-later.
- InputOverlayDrawableButton.kt, InputOverlayDrawableDpad.kt, OverlayArtwork.kt, OverlayColors.kt, OverlayBitmapTint.kt and model/OverlayControl.kt — Eden Emulator Project and contributors; GPL-3.0-or-later, per their headers.
- model/OverlayLayout.kt — Copyright 2023 yuzu Emulator Project; GPL-2.0-or-later, used under GPL-3.0-or-later.
- res/drawable/*.xml, res/values/integers.xml and android_settings.h — copied unchanged from the same pinned repository under its GPL terms. SHA-256 provenance is recorded in third_party/eden/PROVENANCE.json.

Pinned Eden source: https://git.eden-emu.dev/eden-emu/eden at 8caacfe80d70fb09f155f8d547b421666f564520. Upstream paths: src/android/app/src/main/java/org/yuzu/yuzu_emu/overlay/.

The Flutter port replaces Android BitmapDrawable/Canvas drawing and emulator JNI calls with the copied artwork, independent touch pointers, relative-centre sticks, circular clamping, sliding D-pad and Bluetooth HID output. Sensitivity, profile serialization, report scheduling and Bluetooth integration are implemented in this application. No Eden emulator core is included or executed.

Keyboard mapping presets were transcribed from pinned Eden/Yuzu Qt and Citra/Azahar Qt mappings. They are starting points; configure corresponding bindings in the receiver. Stored mapping profiles keep their names and assignments when upgraded, while the controller artwork and layout switch to Eden.

Flutter and dependencies retain their bundled licenses, available from About → View licenses. Windows preview engine notices are supplied in the installer bundle's licenses folder. Third-party names remain the property of their respective owners.


## Strato / Skyline overlay

The Strato layout and geometry are ported from strato-emu/strato commit ae1566a48285816a87e81d4aeb40bd2f4e56e60b. Original onscreen Kotlin files retain their MPL-2.0 headers and Skyline Team and Contributors copyright. lib/strato_art.dart is an MPL-2.0 Flutter port of those drawing resources. The root Strato repository license is GPL-3.0; file-level MPL notices are retained. See MPL-2.0.txt and third_party/strato/PROVENANCE.json. Modified source and originals are supplied with every build.

## Final original Citra overlay

The Citra layout uses original PNGs and vector artwork from nightly-2104, commit 0ff3440, source archive citra-unified-source-20240303-0ff3440.tar.xz, independently hash-verified in the source review. Original Citra overlay sources, resource coordinates and GPL license are retained in third_party/citra. This is the original final-release layout, not an Azahar replacement. No emulator core is built or executed.

DejaVu Sans is bundled only as a cross-platform fallback for Strato control symbols. Font notices and redistribution terms are in DEJAVU-LICENSE.txt and About → View licenses.

The fullscreen editor follows the Skyline/Strato draggable panel workflow, including selection groups, enable/toggle, scale/opacity, nudge, source colors, grid and reset. Native reference files and MPL notices are retained. Portrait layouts for Strato are explicitly user-created; Skyline does not supply a portrait default.

## Eden desktop input configuration (0.2.23)

The PC keyboard-to-gamepad profile editor adapts Eden's desktop ConfigureInputPlayer, QtConfig and input profile workflow at commit bdfc5a1207d8a3e3fcb4eb18c0b79e85a52ea6c6. Copyright 2026 Eden Emulator Project, with earlier Citra/yuzu GPL-2.0-or-later notices retained in the upstream files. This port is distributed under GPL-3.0-or-later. Original sources, license and provenance are in third_party/eden_desktop. Corresponding source accompanies this installer; no emulator core is included.
