# Device Controller 0.2.9+11

The Device controls order follows the user's keyboard photograph exactly:

| Key | Action |
| --- | --- |
| F1 | Mute |
| F2 | Volume − |
| F3 | Volume + |
| F4 | Browser home |
| F5 | Previous |
| F6 | Play / pause |
| F7 | Next |
| F8 | Back |
| F9 | Lock |
| F10 | Recent apps |
| F11 | Device home |
| F12 | Search |

Print Screen and Calculator follow inside Device controls. Function keys contains only F1–F12. Windows/Ctrl/Shift/Alt remain available; standalone Delete, Mail and the old extra panels are absent.

Browser home (F4) sends Consumer AC Home 0x223. Device home (F11) is a separate system action: Win+D for the receiving PC, Meta+Enter for the receiving phone. Lock sends Win/Meta+L. Recent apps sends Win+Tab for the receiving PC and Consumer AL Select Task/Application 0x1a2 for the receiving phone. Choose Receiving PC or Receiving phone in Device controls. These choices refer to the receiver, regardless of which device runs this sender app.

The old generic Consumer lock command was ignored by the user's receiving PC, so the PC system actions now use keyboard chords on the working keyboard report. Volume and playback still use standard Consumer Control. Windows may cache an earlier report map across app upgrades. The user confirmed that 0.2.8 was installed without removing/re-pairing the controller. Remove the old controller from Windows Bluetooth settings and pair again once to load the current Consumer report format. This is a likely explanation for all Consumer actions being ignored, not a hardware-verified diagnosis.

No Consumer descriptor change is made in 0.2.9. Physical media-key behavior and the earlier connection popup still require testing on the receiving devices. Automated checks verify report contents, ordering, key release, scrolling and system navigation insets.

During this patch the user reported that media controls work after re-pairing. Recent apps still failed with the old Consumer command; the new PC report is Win+Tab and is separately verified in the method-channel test.
