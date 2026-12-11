<p align="center">
  <img src="AirDice/Assets.xcassets/AppIcon.appiconset/AirDice.png" width="104" alt="AirDice app icon">
</p>

<h1 align="center">AirDice</h1>

<p align="center">
  <strong>Shake an AirPod to roll 3D dice.</strong><br>
  An offline dice tray for iPhone and iPad, with motion controls and tap-to-roll.
</p>

<p align="center">
  <img src="docs/badges/platform.svg" alt="iOS and iPadOS 17 or later">
  <img src="docs/badges/swiftui.svg" alt="Built with SwiftUI">
  <img src="docs/badges/offline.svg" alt="Offline gameplay">
  <a href="LICENSE"><img src="docs/badges/license.svg" alt="License permits free redistribution"></a>
</p>

<p align="center">
  <a href="https://github.com/nZiben/AirDice/releases/latest"><strong>Download the source</strong></a>
  &nbsp;·&nbsp;
  <a href="#install-on-iphone">Install on iPhone</a>
  &nbsp;·&nbsp;
  <a href="#motion-demo">Watch the motion demo</a>
  &nbsp;·&nbsp;
  <a href="HARDWARE.md">AirPods compatibility</a>
</p>

<p align="center">
  <img src="AppStore/Screenshots/iPhone/01-classic-board.png" width="210" alt="Classic board with two 3D earbud models ready to roll">
  &nbsp;
  <img src="AppStore/Screenshots/iPhone/02-classic-result.png" width="210" alt="Classic roll showing two six-sided dice and their total">
  &nbsp;
  <img src="AppStore/Screenshots/iPhone/03-rpg-result.png" width="210" alt="RPG roll showing a D20 and a D6">
</p>

## Motion demo

<p align="center">
  <img src="docs/media/airdice-motion.gif" width="380" alt="Motion setup enables AirPods input in the Simulator. Two earbud models rotate, then turn into dice that land and reveal their values and total.">
</p>

<p align="center">
  <em>Recorded in the iOS Simulator with simulated motion. The earbuds rotate while shaking, then turn into dice and reveal the roll once the motion stops.</em>
</p>

## Install on iPhone

The [GitHub release](https://github.com/nZiben/AirDice/releases/latest) contains the source project. Build and sign it on a Mac using Xcode and your own Apple Account. A free Personal Team works for personal testing.

1. Download **Source code (zip)** under **Assets** and unzip it. Open `AirDice.xcodeproj` in Xcode.
2. Sign in under **Xcode → Settings → Accounts**. In the **AirDice** target, open **Signing & Capabilities**, enable **Automatically manage signing**, and choose your **Personal Team** or developer team. If Xcode reports that the bundle identifier is unavailable, choose a unique one.
3. Connect and unlock your iPhone, confirm **Trust This Computer** if prompted, and select your phone as the run destination in Xcode.
4. Enable **Developer Mode** on the phone if prompted. Press **Run** in Xcode to build and install AirDice.

With a free Personal Team, the device provisioning profile expires after seven days. Run the project again in Xcode to renew the installation. [Apple’s device setup guide](https://developer.apple.com/documentation/xcode/running-your-app-on-simulated-or-physical-devices) · [Personal Team limits](https://developer.apple.com/help/account/basics/about-your-developer-account/)

## Play

On first launch, choose **Use AirPods**, **Use device motion**, or **Roll by tapping**. You can reopen motion setup from the status under the AirDice title. Gently shake the active earbud in your hand, then hold it still. The on-screen model follows its rotation and the animation settles on a uniformly drawn result for each die.

| Mode | How it plays |
| --- | --- |
| 🎲 **Classic** | Roll one or two D6 and see each value and the total. |
| 🏆 **Duel** | Take turns rolling two D6. Higher total wins the round. Ties replay. First to three wins takes the duel. |
| 🐉 **RPG** | Mix up to six D4, D6, D8, D10, D12, D20, or D100 dice. The D100 appears as a numbered percentile token. |
| ✨ **D-Side** | Enter your own options and pick one at random with a shake or tap. |

Open Settings to adjust sound, haptics, shake sensitivity, or motion calibration. Roll sounds play through the device speaker. The waveform button opens live diagnostics. Reduce Motion uses a short dissolve, and VoiceOver announces the result. Preferences, player names, and decision options stay on the device.

## Build and test

Open the shared **AirDice** scheme with Xcode 16 or later. Select an installed iOS Simulator runtime and press **Run**. Use **Tap to roll** to try the board, or **Simulate shake** to exercise the motion detector through the labeled Simulator provider. For hardware testing, use an Xcode version that supports the connected device’s iOS version.

Run the engine tests from the repository root with Swift 6:

```sh
swift test --disable-xctest
```

The same tests are included in **Product → Test** with the **AirDice** Xcode scheme. For a command-line Xcode build, with a full installation selected:

```sh
xcodebuild -project AirDice.xcodeproj -scheme AirDice \
  -destination 'generic/platform=iOS Simulator' CODE_SIGNING_ALLOWED=NO build
```

The 14 engine tests passed on macOS, including full 360° tracking, sensor changes, and the distribution of all supported dice in mixed rolls. On an iPhone 16 Pro Max with iOS 18.5, a test build exercised Classic and mixed RPG rolls, a 180° SceneKit rotation, and the facing value or token label for all 160 possible outcomes. The right earbud delivered live samples while effects used the speaker. A handheld AirPods test produced a roll, and build 10 displayed the motion setup sheet on the same iPhone. Classic and RPG tap-to-roll also ran on simulated iPhone and iPad devices.

## Check on a physical iPhone

1. Pair compatible AirPods in Bluetooth Settings. Open AirDice and select **Use AirPods** in Motion setup. Allow **Motion & Fitness** access if prompted.
2. Open **Motion Diagnostics** while wearing the buds. Check for a live source and a sampling frequency above zero. Remove one bud, hold it still, and check which sensor is still sending data.
3. If removing a bud stops the stream, turn off **Automatic Ear Detection** in the AirPods settings and repeat. After reconnecting, use Diagnostics to identify the active bud. Open AirDice Settings, lay that bud flat, and keep it still during calibration.
4. Close AirDice Settings and turn the active bud 90°, then 180°, to compare it with the on-screen rotation. Shake gently in your hand, then hold it still for about a third of a second. Check that one roll starts after you stop, a one-off bump is ignored, and two classic dice reveal individual values and a correct total.
5. Shake continuously for several seconds and confirm that the roll waits until you stop. Check that a brief interruption in the headphone stream cannot trigger a roll. Test reconnect, permission denial, manual rolls, and all game modes. Leave experimental toss off for the initial test.
6. If testing soft toss, enable it in Settings and use a gentle, short release onto a pillow. Record whether throw and landing are captured in Diagnostics. Restore the user’s ear-detection setting after testing.

## Source layout

- `Core/` contains the game rules, motion detector, gesture thresholds and calibration. It builds independently of iOS UI and sensor frameworks.
- `AirDice/MotionProvider.swift` maps Core Motion updates to timestamped samples and handles connection changes. The Simulator provider lives in the same file behind a target condition.
- `AirDice/AirDiceModel.swift` controls roll phases, preference persistence, diagnostics and feedback.
- `AirDice/DiceStage.swift` and `AirDice/DiceGeometry.swift` render and animate original SceneKit geometry.
- `Tests/` covers randomness, Duel rules, motion classification and calibration.

See the [hardware compatibility report](HARDWARE.md) for Apple’s off-ear behavior, known limits, and the hardware verification matrix.

The [listing draft](AppStore/Listing.md), [review notes](AppStore/Review-Notes.txt), and [screenshots](AppStore/Screenshots/) are in `AppStore/`. Source files for the support and privacy pages are in `AppStore/site/dist/`. The app includes an offline copy of its privacy policy in Settings.

## License

You may use and modify AirDice and redistribute it free of charge under the [AirDice License](LICENSE). Paid distribution or paid access to the app or its features is prohibited.
