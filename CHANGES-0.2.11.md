# Device Controller Windows 0.2.11+13

Fixes the reported Windows startup issues:

- Starts with a landscape 1100 × 720 logical-pixel window, centered and capped to the current monitor work area after DPI scaling, including the taskbar and window frame.
- Remembers normal size/position and maximized state per Windows user. Restored bounds are adjusted for DPI and moved back into a usable monitor area when displays change. Controller fullscreen bounds do not replace the normal window preference.
- Removes the explicit System.Runtime.WindowsRuntime load/compiler reference and the AsTask reflection call. The existing Windows helper now waits through WinRT IAsyncInfo/IAsyncOperation interfaces, handling completion, errors, cancellation and timeout. Windows PowerShell runs in MTA.

Keyboard mappings, Bluetooth report descriptors, profiles and Android behavior are unchanged. Keep Android 0.2.10; this release supplies a Windows MSI only.

Validation: 60 Flutter tests and Flutter analysis pass. Window-bound tests cover high DPI, taskbars, small displays, negative monitor coordinates, disconnected monitors and restoring a custom size. The C# 5 helper compiles; fake-operation tests cover success, delayed completion, cancellation, failure and timeout without the missing bridge assembly. Existing keyboard/Consumer report checks pass. Native Windows runner is cross-compiled and the MSI is extracted and compared against the prepared bundle.

These tests do not run the actual Windows WinRT COM projection, Bluetooth adapter or installer UI on this Linux build host. Enable controller, resizing/reopening and real receiver pairing require a Windows device retest. Windows still uses the matching Flutter debug-engine preview.
