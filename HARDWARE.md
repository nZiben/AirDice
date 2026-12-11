# AirDice hardware compatibility

## Public API behavior

AirDice uses one `CMHeadphoneMotionManager` stream. Each sample reports a source of left earbud, right earbud, or unspecified. Apple documents support for audio products with spatial audio and dynamic head tracking, including AirPods Pro. A product advertising spatial audio alone does not establish support. The app checks motion availability and requires a real sample before showing **AirPods live**. [Apple manager documentation](https://developer.apple.com/documentation/coremotion/cmheadphonemotionmanager) · [Sensor source documentation](https://developer.apple.com/documentation/coremotion/cmdevicemotion/sensorlocation-swift.enum) · [Apple Core Motion session](https://developer.apple.com/videos/play/wwdc2023/10179/)

| Scenario | AirDice behavior | Evidence |
| --- | --- | --- |
| Single active AirPod | One motion stream drives the orientation of the on-screen models and can trigger a roll. Diagnostics displays the active source. After a source change or sample gap, tracking resumes from the last displayed pose and gesture detection rearms. | A physical shake triggered a roll on an earlier build. Automated tests cover full turns, rearming and source changes. Live off-ear synchronization in build 9 still needs a handheld trial. |
| Two virtual dice | One gesture triggers two separate uniform draws. Each die reveals its own result. | The physical test produced 4 and 6, with a total of 10. Independence is covered by a seeded ordered-pair test. |
| Independent dual-AirPod tracking | No dual tracking mode. The public interface exposes a single sample stream and AirDice has no mechanism to request simultaneous, separate left and right data. | Public API inspection. |
| Unsupported or disconnected headphones | When Core Motion reports unavailable, AirDice presents a connection hint. **Shake with → iPhone** uses the phone’s motion sensors, and manual rolling is available for all audio accessories. | Headphone stream interruptions were observed on the test iPhone. Phone-motion fallback uses Apple’s onboard motion API. |
| AirPods Max or compatible headphones with head detection | They may expose headphone motion when supported by Core Motion. The physical interaction was designed for a handheld earbud. | Apple describes a similar head-detection disconnect for over-ear hardware. |
| Experimental soft toss | Opt-in. Requires a launch impulse with rotation, a brief low-g window, and a return to measured acceleration. | Synthetic detector tests. Physical verification pending. |
| iOS Simulator | An explicitly labeled provider feeds a synthetic shake sequence to the same detector. | Classic and RPG tap-to-roll ran on simulated iPhone and iPad devices. The engine tests cover synthetic shake detection. |

## AirPods models

Apple’s guide lists AirPods 3, AirPods 4, AirPods 5, AirPods Pro, and AirPods Max as supporting Spatial Audio with head tracking. The earbud families are candidates for AirDice testing. An individual model and firmware combination is supported for hand-held play only once it delivers off-ear motion samples to AirDice. Older AirPods and other headphones can use manual mode whenever Core Motion supplies no stream. [Apple AirPods head-tracking guide](https://support.apple.com/guide/airpods/control-spatial-audio-and-head-tracking-dev00eb7e0a3/27/web/27)

## Automatic Ear Detection

Apple says that with Automatic Ear Detection enabled, taking the buds out of the ears can send a disconnect event to the headphone-motion delegate. Disabling it is the first troubleshooting step when an active stream drops off-ear. Apple does not promise continuous off-ear samples for every model, firmware, routing state, or earbud handoff. AirDice cannot change this setting. [Apple’s connection and ear-detection explanation](https://developer.apple.com/videos/play/wwdc2023/10179/?time=251) · [AirPods settings guide](https://support.apple.com/en-ie/108764)

## Physical verification to record

A signed development build ran on an iPhone 16 Pro Max with iOS 18.5. Earlier trials produced a physical shake roll and audible effects from the iPhone speaker. Core Motion reported live samples from the right and left earbuds at different times, with interruptions in between. A build 9 test run received live data from the right earbud while the roll cues used the speaker. That run also exercised Classic and RPG rolls and verified a 180° rotation in the SceneKit model using a known input. Sustained off-ear tracking and live synchronization between a handheld bud and the screen still need longer trials.

On December 10, 2026, the owner reported that AirDice worked in their hands-on AirPods test. The report did not specify the model, trial count, or time between reconnects.

Build 10 installed and opened on the same iPhone. The first-launch setup sheet displayed the AirPods, device motion, and tap-to-roll choices. The operating system had already authorized AirDice on that device, so this check did not repeat the system authorization prompt.

| Test | Record |
| --- | --- |
| Compare Ear Detection on and off | iPhone model, iOS version, AirPods model and firmware, Bluetooth route, in-ear and off-ear source, mean sampling rate, and interruptions. |
| Try the left bud, the right bud, and then both out of the case | Which sensor the API reports, whether it follows a handoff, and whether old samples clear after disconnect. |
| Compare physical and rendered rotations | Calibrate with the active bud flat, then compare 90° and 180° turns in hand. Check for continuity across the transition to a roll and on reconnect. |
| Shake trials and ordinary handling | Rolls from 20 deliberate shakes separated by stillness, duplicates, misses, and accidental rolls from 20 ordinary handling movements. Repeat with calibration if needed. |
| Reconnect and deny access | Time to resume samples, status text, manual roll availability, and restoration after permission is granted. |
| Optional soft-surface toss | Whether the source captures launch, low-g and landing, and whether ordinary handling causes false positives. |
| Audio, haptics and accessibility | Verify sound and haptic toggles, silent-switch behavior, Reduce Motion, VoiceOver announcements, and the exact displayed roll values. |
