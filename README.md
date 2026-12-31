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

[GitHub Actions](https://github.com/moronicgeek/SunsynkWidget/actions/workflows/release.yml) runs the offline tests and verifies that the app and embedded widget both build for Apple silicon and Intel. Pull requests, pushes to main and manual builds have read-only repository access. Only a version tag can publish a release.

### Signing Mac

The Developer ID private key stays in the macOS Keychain. The workflow checks the public certificate fingerprint in [Scripts/identity.sh](Scripts/identity.sh) for both bundles. Review that pin before switching to a renewed certificate.

For an offline-protocol test followed by a Developer ID signing check, run `Scripts/package.sh v1.0.0 signed-test`. Apple’s timestamp service requires internet access. The resulting ZIP is marked unnotarized and cannot pass the publication checks.

### Publish a version

1. On the signing Mac, configure a Keychain profile once with `xcrun notarytool store-credentials sunsynk-release` and follow the secure prompts. To reuse an existing profile, set `SUNSYNK_NOTARY_PROFILE` to its name.
2. Use a clean checkout of the latest pushed main commit. Authenticate the GitHub CLI with a maintainer account that can create releases and push tags.
3. Run `Scripts/release.sh v1.0.0`, substituting a new semantic version for each release.

The script builds a universal app, signs the extension and host with the hardened runtime, submits to Apple, staples the accepted ticket and tests the extracted ZIP. It uploads a draft with the ZIP and SHA-256 checksum before pushing the matching tag. Actions rebuilds the source and checks the draft commit, asset list, checksum, bundle identifiers, versions, architectures, signing certificate, stapled ticket and Gatekeeper result before publishing. If verification fails, the draft stays unpublished.
