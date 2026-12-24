# 0.2.25+27 — Phone mapping sections and direct typing

Android-only update based on 0.2.24. The delivered Windows installer remains 0.2.23+25.

Both Gamepad and Keyboard mapping modes now use the desktop editor's section order: Left stick, Right stick, D-pad, Buttons, Shoulders and Other buttons. Citra uses Circle pad and C-stick titles. Rows are filtered to each controller's supported controls, including optional controls available in its layout editor. All existing 26 Eden, 24 Strato and 23 Citra assignments remain editable. Sections use one column on phones and up to three columns at wider widths, with the existing app theme and navigation insets.

The phone keyboard tab now sends completed input directly to the receiver and resets the local input buffer after each commit. The field displays no local transcript. A nonprinting IME anchor supports repeated Backspace even when this input sink contains no remote document history. Active composition waits for commit; newline, pasted text, modifier ownership and stale-session cancellation are preserved. The existing 1,024-character limit applies to each committed input rather than the length of a local transcript. Unsupported characters are rejected before sending.

Mapping storage, gamepad report routing, Bluetooth native code, notifications, device controls and the desktop profile editor are unchanged. Android uses the same development signing identity, allowing an update over previous builds. Hardware receiver and real phone IME testing remain necessary.
