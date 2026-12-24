# 0.2.24+26 — Phone mapping rows

Android-only update based on 0.2.23 source, retaining the delivered Windows 0.2.23 installer. Eden, Strato and Citra phone mapping screens now show one source touch control per row and one assigned output on the right. A Gamepad/Keyboard segmented switch selects the output and the displayed assignments. The old Keyboard output / PC input columns are removed from the phone editor.

Gamepad mode supports editable control-to-action routing, including buttons, D-pad directions and analog stick directions. Analog magnitude survives remapping; many controls may share an output, swaps do not cascade and Unassigned disables an assignment. Keyboard mode retains existing keys/modifier combinations. Switching output does not erase either mapping set. Both maps are shared by the layouts in their profile and saved with the profile.

Mapping rows follow each controller's supported controls, including optional controls available in the layout editor. Eden has 26 source actions, Strato has 24 including stick clicks, and Citra has 23 with Circle pad / C-stick and Start / Select labels. Citra does not show L3, R3 or Capture inputs. The menu control remains an app action.

Existing profile files load with identity gamepad mappings; existing keyboard mappings, placements and settings are retained. Bluetooth native code, descriptors, notification behavior, keyboard deck and the desktop profile editor are unchanged. No Windows installer accompanies this phone update.

See validation receipts in the build environment for software checks and rendered screens. Physical receiver testing remains necessary.
