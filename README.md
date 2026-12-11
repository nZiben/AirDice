# AirDice

AirDice is an offline SwiftUI game for iPhone and iPad on iOS 17 and later. The first-launch sheet offers AirPods, device motion, or tap-to-roll. Reopen it from the motion status below the AirDice title. Shake a motion-compatible earbud in your hand for as long as you like, then hold it still briefly to roll. The on-screen models follow the active earbud’s full rotation while you shake. When you stop, the animation starts from the last measured orientation. Each die uses a separate uniform draw from Swift’s system random number generator. The animation settles on those values regardless of how the earbud lands.

| Mode | Play |
| --- | --- |
| Classic Dice | Roll one or two D6. The board shows each value and the total. |
| Duel | Two named players alternate rolling two D6. Higher total wins the round. Ties replay. First to three wins takes the duel. |
| RPG Dice | Build a pool of up to six D4, D6, D8, D10, D12, D20, or D100 dice. The D100 appears as a numbered percentile token. |
| D-Side | Add your options in game setup. A gesture or tap chooses one with equal probability. |

Open the gear for sound, haptics, sensitivity, or calibration. You hear a rattle while shaking, an impact when the roll starts, and a cue when the result appears. AirDice holds its speaker route while it’s open with sounds enabled, including in Silent Mode. Turn off **Sound effects** in AirDice to mute them. The waveform opens live motion diagnostics. The 3D board uses programmatically modeled earbuds and dice. Reduced Motion uses a short dissolve, and VoiceOver announces the result. Preferences, player names, and options are stored locally. Calibration sets a neutral pose and records stillness thresholds for the active source for the current session. After a gap or a switch between earbuds, tracking resumes from the last displayed pose.

## Build and run

1. Open `AirDice.xcodeproj` with Xcode 16 or later and select the shared **AirDice** scheme.
2. To run in Simulator, select an installed iOS device runtime and press **Run**. Use **Tap to roll** or **Simulate AirPods shake**. The Simulator provider is labeled in the UI and drives the production gesture detector.
3. To install on an iPhone, use a version of Xcode that supports the connected device’s iOS version. Select your signing team in the AirDice target’s **Signing & Capabilities**, choose the device, and press **Run**. Enable Developer Mode on the iPhone if prompted. Change the bundle identifier if required by your signing team.

No packages, server, account, network permission, or paid APIs are required to run the app. The Xcode signing account is for installing a development build on a device.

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
