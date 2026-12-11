# printx-app

Open-source phone app for the **Evebot Print X** handheld printer, replacing Evebot's
abandoned PrinterX app. No cloud, no account, no Bluetooth workarounds.

Part of [**printx-liberated**](https://github.com/theNorr/printx-liberated) - start there
for the overview, the protocol and the print format.

> **Status: planned.** Until it exists you can already print from your phone through the
> system print dialog, using the
> [printer app](https://github.com/theNorr/printx-printer-app) or the
> [Python bridge](https://github.com/theNorr/printx-liberated#quick-network-printer-bridge-python).

## Planned features

* Image printing with an exact preview: mono or colour, width in mm, dithering
* Text and labels
* *Share → Print with Print X* from the gallery and other apps
* Finds the printer automatically on your network (or use its own Wi-Fi), manual address
  as fallback
* Flutter (Android first, iOS possible), built and signed by GitHub Actions, APKs under
  Releases

Works with the stock firmware over the printer's own Wi-Fi, and on your home network with
[printx-firmware](https://github.com/theNorr/printx-firmware).

## License

MIT, see [LICENSE](LICENSE).
