# printx-app

Open-source Android app for the **Evebot Print X** handheld printer, replacing Evebot's
abandoned PrinterX app. No cloud, no account, no Bluetooth workarounds.

Part of [**printx-liberated**](https://github.com/theNorr/printx-liberated) - start there
for the overview, the protocol and the print format.

> Not affiliated with or endorsed by Evebot / Shenzhen Eve-Innovations.

## Download

Get `printx.apk` from the newest [release](https://github.com/theNorr/printx-app/releases)
and open it on your phone (Android asks you to allow installs from your browser or file
manager once). Every push to `main` is built, tested and signed by GitHub Actions. The APK is for 64-bit ARM phones (practically every phone from the last years).

## Features

* **Images** from the gallery or the camera, with a preview of exactly what will be printed
  (scaled to the printer's resolution and dithered), width in mm, rotate, trim margins
* **Text and labels**: letter height in mm, bold, alignment, optional label frame
* **Share → Print X** from any app, for images and text
* **Finds the printer** on your network or on its own Wi-Fi (192.168.4.1), or enter its address
* **By hand or in the A4 kit**: in the kit the printer is moved and the paper fed
  automatically; low or high print density (high prints every line twice)
* Black or tri-color cartridge (the A4 kit prints black only), cancel during printing, and
  the app tells you which strip to sweep next
* Light and dark theme

Works with the stock firmware over the printer's own Wi-Fi, and on your home network after
[printx-firmware](https://github.com/theNorr/printx-firmware).

Already have the [printer app](https://github.com/theNorr/printx-printer-app) or the
[Home Assistant add-on](https://github.com/theNorr/printx-ha)? Then you can also print from
the normal Android print dialog. This app adds the preview, labels and the step-by-step
sweep guide.

## Build

Flutter (stable). The Android project is generated around the files in `android/`:

```
flutter create --org io.github.thenorr --project-name printx --platforms android .
flutter test
flutter build apk --release
```

The encoder in `lib/printer/encoder.dart` is a port of the reference implementation and is
tested against it byte for byte (`test/encoder_test.dart`).

Release signing in CI uses the repository secrets `KEYSTORE_BASE64` (the keystore,
base64) and `KEYSTORE_PASSWORD`, key alias `printx`. Without them the APK keeps a temporary
debug signature, and you have to uninstall before installing the next build.

## License

MIT, see [LICENSE](LICENSE).
