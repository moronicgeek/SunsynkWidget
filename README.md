# Sunsynk for Mac

A standalone macOS 14+ app and WidgetKit extension based on the GoodWe widget. The app talks directly to the E-Linter over the local network. No account, cloud service or Python installation is needed.

## Use

1. Open Sunsynk and allow Local Network access. **Scan** tries the entered address and nearby devices already visible in the Mac’s IPv4 neighbour cache with the observed E-Linter vendor prefix. It checks inverter type 3 and tries both telemetry blocks before saving the first working address. If a device is missing from that cache or uses another prefix, enter its private IPv4 address and choose **Connect**.
2. Right-click the desktop, choose **Edit Widgets**, then search for **Sunsynk**. Add a small, medium or large widget. Right-click it and choose **Edit Widget** to choose two, four or six stats.
3. Close the window to keep monitoring in the menu bar. Quitting stops the reader. **Open at login** is optional.

The app polls every 20 seconds by default. The widget requests a new snapshot about every five minutes and shows the sample time. macOS may delay refreshes. **Refresh widget** checks the entered address and requests a timeline update. The widget only reads cached stats on loopback at port 18077. Other local processes can read those stats too.

## Readings

Only Modbus function 03 is implemented. The app reads register 0 for identification, 150–194 for live readings and 312–319 for BMS data over HTTP POST to the logger. It waits 450 ms between requests and backs off to five minutes after failures. The last successful sample stays in memory during a failure with an error indicator.

- Inverter SOC may reflect just the communicating BSLBATT bank. Combined charge is unknown.
- Positive battery current means discharge. BMS current is sign-normalized. Estimated Lemoen power is the difference in currents times inverter battery voltage. Small, delayed and inconsistent differences are hidden. This estimate can include other loads, sensor error and timing differences.
- PV power is the sum of registers 186–188. Nighttime readings were checked. Daytime string output and export direction still need comparison against the inverter screen.
- Grid direction uses positive import. Grid power near zero alone says nothing about grid availability.

## Development

Open SunsynkWidget.xcodeproj in Xcode or run `./build.sh` with Xcode. After editing project.yml, run `xcodegen generate` and commit the updated project. The build produces an ad hoc signed universal app in `.build/DerivedData/Build/Products/Release/`. Keep one installed copy running at a time. The app and widget use separate bundle identifiers from GoodWe.

Run `./test.sh` for offline protocol and failure checks. With the app quit, `./test.sh --live` tries a discovered logger, or append its private IPv4 address. The live check performs a single read-only sample.

## Releases

[Run the GitHub Actions workflow](https://github.com/moronicgeek/SunsynkWidget/actions/workflows/release.yml) from a browser. Select **Run workflow**, choose **main**, enter a version such as `v1.0.0` and run it. Leave the version blank to test without publishing. The release runs on GitHub-hosted Macs, so your computer can be offline.

You can also run `Scripts/release.sh v1.0.0` from an authenticated GitHub CLI or push a `vX.Y.Z` tag pointing to the current main commit. For the browser and CLI paths, GitHub creates the tag when the release is published. Use a new version for every published release.

Pull requests and ordinary pushes to main run offline tests and build the universal app and widget without signing credentials. For releases, a fresh macOS runner imports the pinned Developer ID identity into a temporary Keychain, signs both bundles, submits the app to Apple, staples the ticket and checks the extracted ZIP. A separate job verifies the signatures, certificate fingerprint, versions, architectures, SHA-256 checksum, notarization ticket and Gatekeeper result. It compares the uploaded draft files with the verified files before making the release public.

### Maintainer setup

The `release` GitHub environment permits deployments from the `main` branch and `v*` tags. Limit write access to trusted maintainers. Review workflow and signing script changes before merging. Only the signing step receives the five encrypted environment secrets.

| Secret | Value |
| --- | --- |
| `CSC_LINK` | Base64-encoded, password-protected Developer ID Application PKCS#12 with the signing key |
| `CSC_KEY_PASSWORD` | Password for the PKCS#12 |
| `APPLE_API_KEY_ID` | App Store Connect team key ID |
| `APPLE_API_ISSUER` | Team issuer ID |
| `APPLE_API_KEY_P8` | Contents of the team API key file |

Keep key files out of the checkout. Update [the certificate fingerprint](Scripts/identity.sh) when rotating the signing identity. For a local signing test only, `Scripts/package.sh v1.0.0 signed-test` uses the matching Keychain identity and produces a clearly marked, unnotarized ZIP.
