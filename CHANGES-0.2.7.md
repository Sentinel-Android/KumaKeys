# Device Controller 0.2.7

- The extra key bank contains F1 through F12, Print Screen and Calculator. Print Screen and Calculator remain visible in either key view.
- A segmented Function keys / Media keys switch uses the Keyboard / Gamepad switch design.
- Removed the standalone Delete key as requested. Physical keyboard Delete forwarding remains available.
- Removed the Windows shortcut panel, on-screen Windows modifier, unrelated application/brightness buttons and the Additional keys panel (including Space and letters).
- The selected portable KM7321W row actions are volume down/up, mute, browser home, previous track, play/pause, next track, browser back and search. They use standard HID Consumer Control commands; no Windows-key shortcut is substituted.
- A swipe starting on a key is discarded before any press. A short tap sends on release, with a 40 ms press interval; a stationary 160 ms hold supports independent modifier/key touches. Touches during page scrolling are ignored.
- Layout, Sticks and Mappings pages now respect bottom and side system navigation insets.
- Phone reconnect checks the real HID connection, restores an active link at registration and avoids duplicate incoming/outgoing connection attempts.

Install the new APK on the phone acting as controller. Install the MSI only when using the PC as controller. On the receiving device, forget the existing controller and pair again once after updating, so it reloads the changed media descriptor. No receiver companion is required.

Please retest the specific phone Connect-button → Windows receiver path and media controls after fresh pairing. The Android system popup has not been hardware-verified here.

Reference inspected: Dell KM7321W/KB7221W product image and the Dell user guide. Dell’s generic current external-keyboard article describes several models, so its row is not treated as an exact KM7321W legend map.

https://www.dell.com/support/product-details/en-in/product/dell-premier-multi-device-wir-kybrd-mse-km7321w/resources/manuals
https://i.dell.com/is/image/DellContent/content/dam/ss2/product-images/peripherals/input-devices/dell/keyboards/km7321w/global-spi/ng/dell-keyboard-mouse-km7321w-pdp-relsize-500-ng.psd?fmt=png-alpha
