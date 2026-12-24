# Editor and range audit — 0.2.6

This audit covers the implemented layout/adjustment controls. These are Flutter ports; this app does not embed the emulator activities or claim every option in their original menus.

| Item | Eden | Strato / Skyline-derived | Original Citra nightly-2104 |
|---|---|---|---|
| Artwork | Original vectors rendered to PNG | Port of upstream shape resources and button glyphs | Original xxxhdpi PNGs; Home vector rendered to PNG |
| Position anchor | Centre, normalized portrait/landscape positions | Centre, width-based 2074/874 reference aspect, bottom aligned | Top-left, original portrait/landscape integer resources |
| Individual control scale | 0.5–4, step 0.1, default 1 | 0.5–2.5, default 1 | Not exposed upstream; not added here |
| Overall size | Source slider 0–150, default 50; factor (value+50)/100 | Per-control scale | 50–200%, default 100%; source slider stores percent minus 50 |
| Opacity | Overall 0–100%, default 100% | Per-control 0–255, default 128 | No new opacity slider |
| Relative-centre sticks | Default true | Default false | Default true |
| Sliding D-pad | Default true | Four directional buttons | Default true |
| Saved positions | Portrait/landscape separate | Source landscape default; separately user-created portrait | Portrait/landscape separate |
| Saved profiles in this app | Own namespace and last selected profile | Own namespace and last selected profile | Own namespace and last selected profile |

Eden ranges/defaults were checked against OverlayArtwork.kt, OverlayControl.kt, integers.xml, dialog_overlay_scale.xml, EmulationFragment.adjustOverlay and android_settings.h. Strato values were checked against OnScreenButton, OnScreenItemDefinitions and OnScreenConfiguration. Citra values were checked against InputOverlay, integers.xml, EmulationFragment.showAdjustScaleDialog and EmulationMenuSettings. Pinned source provenance is retained in third_party.

The fullscreen editor now includes the user-requested Skyline-style draggable/collapsible panel, Select All/group adjustment, enabled state, Strato toggles and original SwitchColors choices, normalized scale/opacity display, grid, nudge and resets. Strato stick labels L/R are shown. Control canvas SafeArea padding was removed: the source's geometry is applied against the full screen. A regression test uses a 64px camera inset and checks the source shoulder centre at 10% of the full width.

Skyline supplies no portrait default. In 0.2.6, Strato's old landscape-derived portrait strip is replaced by an explicit custom-portrait creation flow; the saved portrait is independent. Other modes retain source-defined portrait layouts. Native controller orientation changes now neutralize and restart input without a Resume dialog; stale report/monitor errors cannot pause a newer session.

Layout profiles, one-shot typing modifiers, Bluetooth name configuration and HID output sensitivity are application features. This is a Flutter implementation of the editor workflow, not an embedded emulator activity. Upstream game/display/touch injection, Eden color libraries, Strato extended activation-region/pair-touch handling and emulator automation remain outside this revision.
