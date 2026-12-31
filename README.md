# IosEffects

A motion graphics and compositing app for iPhone (iOS 17+). Built with SwiftUI, Metal, Core Image,
AVFoundation and Vision. No Mac is needed: GitHub Actions builds an unsigned `.ipa` on every push.

Progress is tracked in [FEATURES.md](FEATURES.md).

## 1. Download the IPA

1. Sign in to GitHub and open this repo's **Actions** tab.
2. Open the latest **Build IPA** run with a green check.
3. Scroll to **Artifacts** and download **IosEffects-ipa**.
4. GitHub wraps artifacts in a zip. Unzip it to get `IosEffects.ipa`.

## 2. Install with Sideloadly (Windows)

1. Install **iTunes** and **iCloud** from Apple's website. The Microsoft Store versions do not work with Sideloadly.
2. Install [Sideloadly](https://sideloadly.io).
3. Plug in the iPhone, unlock it and tap **Trust This Computer**.
4. Open Sideloadly and drag `IosEffects.ipa` in.
5. Enter your Apple ID and press **Start**. Type the password only into Sideloadly's own prompt.

## 3. First launch on the iPhone

1. **Settings → General → VPN & Device Management** → tap your Apple ID → **Trust**.
2. **Settings → Privacy & Security → Developer Mode** → turn it on and restart.
3. Open IosEffects.

## 4. The 7-day limit

Apps signed with a free Apple ID stop opening after 7 days. Sideload the IPA again with the same Apple ID.
Projects live in the app's Documents folder and are kept as long as you don't delete the app.
They also appear in the **Files** app under **On My iPhone → IosEffects**, so you can back them up.

## Development

The Xcode project is generated from `project.yml` with [XcodeGen](https://github.com/yonaskolb/XcodeGen)
and is never committed.
