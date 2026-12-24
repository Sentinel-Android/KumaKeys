# 0.2.18+20 — rebuild from 0.2.12

The original 0.2.12 source is the baseline. Versions 0.2.13 through 0.2.17 are discarded. This new version number permits normal updates over those test builds.

Disconnect is removed from both apps and the phone notification. Stop controller remains. Disconnect on the receiving device when you want to prevent its reconnect behavior. Phone HID registration, keymaps, profiles and layouts retain the baseline behavior.

PC controls include Enable/Stop controller, Make discoverable, paired devices with Connect, Refresh, Bluetooth settings and Windows-managed PC rename. Hide from new devices is removed. Enable retains connectability for saved receivers; Make discoverable opens a five-minute visibility window, then hides from new devices automatically while keeping the service available. Connect requests a temporary Windows BLE session to the selected paired receiver, waits for an actual keyboard subscription, and reports an error if input readiness does not arrive. A BLE client link alone is not treated as a successful HID connection. Windows/receiver behavior can require reconnecting from the receiver's saved controller entry; hardware checks cannot prove that action works with every receiver.

Check PC Bluetooth hardware is one automatic read-only check. It records Windows/runtime, default adapter identity, LE/Classic and central/peripheral support, radio state and available Bluetooth driver metadata. It works with the controller disabled and does not create a HID service, pair/unpair, toggle radio power or change drivers/settings. While the controller runs, it reads the same capability properties without restarting the controller. Copy diagnostics is PC-only. There are no manual observations, test-result entry fields or Android diagnostic controls.

Software checks cannot exercise physical radio behavior. Test discovery and connection with a receiver after installing. PC capability information is automatically logged; copy the PC diagnostics after pressing the hardware-check button.
