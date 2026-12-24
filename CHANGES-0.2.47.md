# KumaKeys 0.2.47+49

This version updates the Android and Windows editions of Device Controller 0.2.46+48. It keeps the Android package, development signer, Windows installer upgrade family, saved settings and connection protocols.

The launcher and title bar use the KumaKeys logo. System, Light and Dark modes use honey gold accents. On a cold start the app shows the logo and name, then the handwritten aditusan.dev mark. Tap or click to skip. Returning to a running session skips the introduction.

## Settings

- Select the logo or website to open https://kumakeys.aditusan.dev/
- GitHub opens https://github.com/Sentinel-Android/KumaKeys
- Downloads lists Google Play and Microsoft Store with the current device first.
- A long press copies a link. If the operating system cannot open a link, a dialog offers a copy action.
- Select the lower wordmark to open https://aditusan.dev/

The destinations are configured in lib/branding.dart. Google Play uses the existing package ID. Microsoft Store searches by name until a product ID is supplied through the MICROSOFT_STORE_PRODUCT_ID Dart define. Store listings, websites and repositories must exist for the destinations to serve content. This build does not publish them.

## Distribution

Use KumaKeys-Android-0.2.47.apk and KumaKeys-Windows-x64-0.2.47.msi for testing. Android uses a development key. Windows is an unsigned x64 Flutter preview with the debug engine. For Android builds, see [SIGNING.md](SIGNING.md). This repository includes a blank configuration template. Keep all keystores and local credentials private.
