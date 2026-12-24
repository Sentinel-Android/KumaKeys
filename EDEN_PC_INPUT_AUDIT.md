# Eden desktop input reference

Upstream: https://git.eden-emu.dev/eden-emu/eden, pinned commit bdfc5a1207d8a3e3fcb4eb18c0b79e85a52ea6c6. Original desktop configuration, profile, keyboard and settings files, their license notices and hashes are retained in third_party/eden_desktop.

The port follows ConfigureInputPlayer's click-to-bind, bounded four-second capture, cancellation, context-menu Clear and reusable profile workflow. Explicit Save persists mapping edits. New profiles copy the current mapping. Switching away from an unsaved profile asks whether to save or discard it.

QtConfig keyboard defaults are translated to USB physical key usages: A=C, B=X, X=V, Y=Z; left stick=W/S/A/D, right stick=I/K/J/L; D-pad=arrow keys; L=Q, R=E, ZL=R, ZR=T; Plus=M, Minus=N; L3=F, R3=G; Home/Capture unassigned. Left Shift halves left-stick deflection; the right modifier starts unassigned. Qt's generic modifier is represented by an explicitly rebindable physical key.

This app's profile format is flat keyboard-binding JSON rather than Eden INI compatibility. Existing profiles.json is read for migration only; PC mappings are saved atomically to pc-gamepad-profiles.json. Custom imported mappings do not acquire a new modifier automatically. Android's touch profiles remain unchanged.

The output remains the existing 13-byte Bluetooth HID gamepad report. Emulation, controller-type/player selection, mouse, motion and physical gamepad inputs are outside this keyboard-only port. Focus loss and Stop neutralize input without stopping Bluetooth. The lifecycle/input bridge uses existing session guards and rejects stale sessions.
