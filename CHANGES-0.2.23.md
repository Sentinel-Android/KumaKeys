# 0.2.23+25 — PC keyboard-to-gamepad profiles

Windows-only update based on 0.2.22. Android stays on 0.2.22. Its touch controller layouts and notification action are unchanged. The Keyboard tab and Bluetooth helper/launcher are retained.

PC Gamepad now presents profiles and keyboard mappings instead of controller-type/layout selectors, full-screen touch play and placement editing. The desktop editor ports Eden's click-to-bind workflow, four-second polling limit, Escape cancellation, right-click Clear, explicit profile saving and default keys. New profiles start from the current mapping; rename, delete, reset and save/discard on selection changes are provided.

Keyboard mappings cover gamepad buttons, D-pad, both sticks and half-deflection stick modifiers. Start gamepad captures input while the app is focused. Stop gamepad ends input while Bluetooth stays enabled. Focus, tab, receiver and session changes disarm input, and a late Begin cannot reactivate a stopped session. Unsaved mapping drafts are retained while scrolling/changing tabs.

Desktop profiles use a separate atomic JSON file, leaving the old profile file intact. Named/custom legacy keyboard mappings are imported. Untouched controller defaults collapse to one Default profile using the Eden keyboard defaults. Invalid profile data is not overwritten silently.

See EDEN_PC_INPUT_AUDIT.md for source attribution and scope. Software tests and a rendered desktop review are required before packaging; actual receiver-side gamepad recognition remains a hardware test.
