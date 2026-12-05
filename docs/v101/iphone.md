# Sleep on iPhone (2026-12-06)

Apple only lets a Mac with Xcode turn a project into an iPhone app (`.ipa`). Godot on this Windows PC can do
everything up to that point, and now does.

## What is done

- `game/export_presets.cfg` has an **iOS** preset: Xcode project only, bundle id `com.aljayleodones.interior` (the
  same as Android), version 1.01.0 / build 101, iOS 14+, iPhone and iPad, arm64, the same files as the APK (no tests,
  no `assets/built`, no `bin/`: the C++ library is Windows only, so phones run the GDScript, as on Android).
- Phone mode now starts on any phone: the 14 checks that read `OS.has_feature("android")` (touch controls and the
  phone layout through `interior.gd` `mobile`, the preload guard in `boot.gd`, the phone loading tips, the weapon
  cache size, room lighting, the load clock) read `OS.has_feature("mobile")`, which is Android and iOS. On PC nothing
  changes (both are false there).
- Exported: `builds/ios/` (the Xcode project, `Interior.pck` 1.68 GB) and `builds/Sleep-1.01.0-ios-xcode.zip`
  (1.78 GB) to copy to a Mac. Log: `work/v101/export_ios.log` (only warning: the `.ipa` can only be built on macOS).
  The same with `.local/tools/Godot_v4.7.2-stable_win64_console.exe --headless --path game --export-release "iOS"
  <abs>/builds/ios/Interior.xcodeproj`.
- Rendering: phones use the Compatibility renderer (`rendering_method.mobile="gl_compatibility"`), which on iOS is
  Apple's OpenGL ES. **Not run on an iPhone yet**: there is no Mac or iPhone here.

## What the owner needs

1. **A Mac** with Xcode (any Apple Silicon Mac; or a rented cloud Mac: MacinCloud, AWS EC2 Mac, a GitHub Actions
   macOS runner).
2. **An Apple account**:
   - Free Apple ID: installs on your own iPhone from Xcode; the app stops opening after 7 days until reinstalled.
   - Apple Developer Program (99 USD a year): TestFlight for up to 10,000 testers by link, and the App Store.

## Without a Mac: the cloud build (`.github/workflows/ios.yml`)

GitHub's own Mac builds it (free for this public repository): Actions tab > "Build iPhone app" > Run workflow. It
downloads Godot 4.7.2 and its iOS template, imports the project, exports the iOS preset, builds it with Xcode
unsigned, and attaches `Sleep-<version>.ipa` to the GitHub release `ios-<version>` (a pre-release).
From the command line: `gh workflow run ios.yml -R lemonquake/interior`.

Install it on your iPhone from Windows with **Sideloadly** (sideloadly.io) and a free Apple ID: it signs the `.ipa`
for your phone. Free Apple ID limits: the app needs re-installing every 7 days, at most 3 such apps.

**Status (2026-12-06):** the first run (47551869508) did not start: "The job was not started because your account is
locked due to a billing issue." The owner has to clear that in GitHub > Settings > Billing; then run it again. Not yet
seen to finish: the first real run may need fixes (import time, disk space, Xcode version).

## On the Mac

1. Unzip `Sleep-1.01.0-ios-xcode.zip`, open `Interior.xcodeproj` in Xcode.
2. Target **Interior** > Signing & Capabilities: tick "Automatically manage signing", pick your Team (this replaces
   the placeholder team `SETTEAMID0`). If the bundle id is taken, change it there.
3. Plug in the iPhone (Developer Mode on: Settings > Privacy & Security), pick it as the run target, press Run.
4. For TestFlight: Product > Archive > Distribute App > App Store Connect.

Or put the real Team ID in the preset (`application/app_store_team_id`) before exporting, and the project opens
signed already.

## Open

- First run on a real iPhone: boot, touch controls, frame rate, memory (the pack is 1.68 GB; 3 GB+ iPhones advised).
- Publishing: `publish.py` has no iOS step; TestFlight/App Store go through App Store Connect, not the VPS.
