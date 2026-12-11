import Testing
import simd
#if SWIFT_PACKAGE
@testable import AirDiceCore
#else
@testable import AirDice
#endif

struct DiceTests {
    @Test func testMixedDiceCoverEveryValueAtComparableRates() {
        var random = SeededRandom()
        let dice = Die.allCases
        let trials = 50_000
        var counts = dice.map { Array(repeating: 0, count: $0.rawValue) }
        for _ in 0..<trials {
            let roll = Dice.roll(dice, using: &random)
            guard roll.map(\.die) == dice else {
                Issue.record("Roll changed the requested dice")
                return
            }
            for (index, result) in roll.enumerated() {
                guard (1...result.die.rawValue).contains(result.value) else {
                    Issue.record("\(result.die.label) returned \(result.value)")
                    return
                }
                counts[index][result.value - 1] += 1
            }
        }
        for (index, die) in dice.enumerated() {
            let expected = Double(trials) / Double(die.rawValue)
            let tolerance = 6 * expected.squareRoot()
            #expect(counts[index].allSatisfy { abs(Double($0) - expected) < tolerance })
        }
    }

    @Test func testTwoD6SampleEveryOrderedPairAtComparableRates() {
        var random = SeededRandom()
        var counts = Array(repeating: 0, count: 36)
        for _ in 0..<36_000 {
            let values = Dice.roll([.d6, .d6], using: &random)
            counts[(values[0].value - 1) * 6 + values[1].value - 1] += 1
        }
        // Fixed seed and a wide deterministic bound catch biased mapping and shared outcomes.
        #expect(counts.allSatisfy { (850...1_150).contains($0) })
    }

    @Test func testDecisionSelectsOnlyEnteredOptionsWithEqualOpportunity() {
        var random = SeededRandom()
        #expect(Dice.choose([], using: &random) == nil)
        #expect(Dice.choose(["Only option"], using: &random) == "Only option")
        let options = ["North", "South", "Stay"]
        var counts: [String: Int] = [:]
        for _ in 0..<3_000 {
            if let choice = Dice.choose(options, using: &random) { counts[choice, default: 0] += 1 }
        }
        #expect(Set(counts.keys) == Set(options))
        #expect(counts.values.allSatisfy { (875...1_125).contains($0) })
    }

    @Test func testDuelAlternatesReplaysTiesAndEndsAtThreeWins() {
        var duel = Duel()
        #expect(duel.record(7) == .firstRoll(7))
        #expect(duel.turn == 1)
        #expect(duel.record(7) == .tie(7))
        #expect(duel.wins == [0, 0])
        #expect(duel.turn == 0)
        #expect(duel.record(3) == .firstRoll(3))
        #expect(duel.record(6) == .roundWinner(1))
        for score in 1...3 {
            #expect(duel.record(9) == .firstRoll(9))
            #expect(duel.record(5) == (score == 3 ? .gameWinner(0) : .roundWinner(0)))
        }
        #expect(duel.wins == [3, 1])
        #expect(duel.record(12) == nil)
    }
}

struct MotionTests {
    @Test func testPoseTracksFullTurnsRelativeToCalibration() {
        var pose = MotionPose()
        let reference = simd_quatf(angle: 0.7, axis: SIMD3(0, 0, 1))
        pose.calibrate(makeSample(time: 1, orientation: reference))
        let direction = SIMD3<Float>(1, 0, 0)
        let expected: [SIMD3<Float>] = [SIMD3(0, 0, -1), SIMD3(-1, 0, 0), SIMD3(0, 0, 1), direction]
        for (index, result) in expected.enumerated() {
            let angle = Float(index + 1) * .pi / 2
            let turn = simd_quatf(angle: angle, axis: SIMD3(0, 1, 0))
            pose.consume(makeSample(time: 2 + Double(index), orientation: reference * turn), newStream: false)
            #expect(simd_distance(pose.orientation.act(direction), result) < 0.001)
        }
    }

    @Test func testPoseDoesNotJumpWhenMotionResumesFromADifferentReference() {
        var pose = MotionPose()
        let direction = SIMD3<Float>(1, 0, 0)
        pose.consume(makeSample(time: 1), newStream: true)
        let quarterTurn = simd_quatf(angle: .pi / 2, axis: SIMD3(0, 0, 1))
        pose.consume(makeSample(time: 1.1, orientation: quarterTurn), newStream: false)
        let held = pose.orientation.act(direction)

        let newReference = simd_quatf(angle: 1.5, axis: SIMD3(0, 1, 0))
        pose.consume(makeSample(time: 2, source: .right, orientation: newReference), newStream: true)
        #expect(simd_distance(pose.orientation.act(direction), held) < 0.001)
        pose.consume(makeSample(time: 2.1, source: .right, orientation: newReference * quarterTurn), newStream: false)
        #expect(simd_distance(pose.orientation.act(direction), -direction) < 0.001)
    }

    @Test func testQuietSingleBumpOneWayMotionAndUnrotatedShakingDoNotTrigger() {
        var rig = Rig()
        rig.rest()
        rig.feed(2, spin: 8)
        rig.rest()
        for _ in 0..<5 { rig.feed(1.2, spin: 4) }
        rig.rest()
        rig.shake(spin: 0)
        rig.rest()
        #expect(rig.gestures == [])
    }

    @Test func testShakeRollsOnceAfterStoppingEvenAfterFiveSeconds() {
        var rig = Rig()
        rig.shake()
        #expect(rig.gestures == [])
        rig.rest()
        for _ in 0..<30 { rig.shake() }
        #expect(rig.isShaking)
        #expect(rig.gestures.isEmpty)
        for _ in 0..<4 { rig.feed() }
        #expect(rig.gestures.isEmpty)
        rig.feed(0.35)
        rig.rest()
        #expect(!rig.isShaking)
        #expect(rig.gestures == [.shake])
        rig.rest()
        rig.shake()
        #expect(rig.gestures == [.shake])
        rig.rest()
        #expect(rig.gestures == [.shake, .shake])
    }

    @Test func testMissingSamplesAndEarbudChangesDoNotReleaseAHeldShake() {
        var rig = Rig()
        rig.rest()
        rig.shake()
        #expect(rig.isShaking)
        rig.feed()
        rig.time += 1
        rig.rest()
        #expect(!rig.isShaking)
        #expect(rig.gestures.isEmpty)

        rig.shake()
        #expect(rig.isShaking)
        rig.source = .right
        rig.rest()
        #expect(!rig.isShaking)
        #expect(rig.gestures.isEmpty)
    }

    @Test func testSourceChangeAndLongGapDiscardPartialGestures() {
        var rig = Rig()
        rig.rest()
        rig.feed(1.2, spin: 4)
        rig.feed(-1.2, spin: 4)
        rig.source = .right
        rig.feed(1.2, spin: 4)
        #expect(rig.gestures == [])
        rig.rest()
        rig.feed(1.2, spin: 4)
        rig.feed(-1.2, spin: 4)
        rig.time += 1
        rig.feed(1.2, spin: 4)
        #expect(rig.gestures == [])
        rig.rest()
        rig.shake()
        rig.rest()
        #expect(rig.gestures == [.shake])
    }

    @Test func testDuplicateAndOutOfOrderSamplesAreIgnored() {
        var rig = Rig()
        rig.rest()
        rig.feed(1.2, spin: 4)
        let previous = rig.time
        rig.time -= 0.06
        rig.feed(-1.2, spin: 4)
        rig.time = previous - 0.12
        rig.feed(-1.2, spin: 4)
        rig.time = previous
        rig.feed(1.2, spin: 4)
        #expect(rig.gestures == [])
        rig.feed(-1.2, spin: 4)
        rig.feed(1.2, spin: 4)
        #expect(rig.isShaking)
        #expect(rig.gestures == [])
        rig.rest()
        #expect(rig.gestures == [.shake])
    }

    @Test func testSensitivityChangesTheImpulseCutoff() {
        var low = Rig(thresholds: MotionThresholds(sensitivity: 0))
        var high = Rig(thresholds: MotionThresholds(sensitivity: 1))
        low.rest()
        high.rest()
        low.shake(amplitude: 0.60)
        high.shake(amplitude: 0.60)
        low.rest()
        high.rest()
        #expect(low.gestures == [])
        #expect(high.gestures == [.shake])
    }

    @Test func testTossNeedsTheOptInAndASustainedLowGWindow() {
        var off = Rig()
        var short = Rig(thresholds: MotionThresholds(tossEnabled: true))
        var toss = Rig(thresholds: MotionThresholds(tossEnabled: true))
        off.rest()
        short.rest()
        toss.rest()
        off.toss()
        short.toss(lowGCount: 1)
        toss.toss()
        #expect(off.gestures == [])
        #expect(short.gestures == [])
        #expect(toss.gestures == [.toss])
    }

    @Test func testCalibrationRequiresAContinuousStillWindow() {
        var calibration = MotionCalibration()
        for index in 0..<25 {
            guard case .collecting = calibration.consume(makeSample(time: Double(index) * 0.04)) else {
                Issue.record("Calibration finished before a full window")
                return
            }
        }
        _ = calibration.consume(makeSample(time: 1, x: 1))
        for index in 0..<32 {
            guard case .collecting = calibration.consume(makeSample(time: 1.04 + Double(index) * 0.04, x: 0.1)) else {
                Issue.record("Moving restarted the calibration window")
                return
            }
        }
        let update = calibration.consume(makeSample(time: 2.32, x: 0.1, spin: 0.1))
        guard case let .finished(acceleration, rotation) = update else {
            Issue.record("Still window failed")
            return
        }
        #expect(abs(acceleration - 0.1) < 0.001)
        #expect(abs(rotation) < 0.001)
    }
}

private struct Rig {
    var thresholds = MotionThresholds()
    var source = MotionSample.Source.left
    var time = 0.0
    var gestures: [Gesture] = []
    private var detector = GestureDetector()

    var isShaking: Bool { detector.isShaking }

    init(thresholds: MotionThresholds = MotionThresholds()) {
        self.thresholds = thresholds
    }

    mutating func feed(_ x: Double = 0, spin: Double = 0, y: Double = 0) {
        time += 0.06
        if let result = detector.consume(makeSample(time: time, x: x, spin: spin, y: y, source: source), thresholds: thresholds) {
            gestures.append(result)
        }
    }

    mutating func rest() { for _ in 0..<7 { feed() } }

    mutating func shake(amplitude: Double = 1.2, spin: Double = 4) {
        for sign in [1.0, -1.0, 1.0] { feed(sign * amplitude, spin: spin) }
    }

    mutating func toss(lowGCount: Int = 3) {
        feed(1.1, spin: 4)
        for _ in 0..<lowGCount { feed(y: 1) }
        feed(y: -0.2)
    }
}

private func makeSample(time: Double, x: Double = 0, spin: Double = 0, y: Double = 0,
                        source: MotionSample.Source = .left, orientation: simd_quatf = MotionPose.neutral) -> MotionSample {
    MotionSample(timestamp: time, acceleration: Vector3(x: x, y: y, z: 0),
                 rotation: Vector3(x: 0, y: spin, z: 0), attitude: .zero,
                 orientation: orientation, gravity: Vector3(x: 0, y: -1, z: 0), source: source)
}

private struct SeededRandom: RandomNumberGenerator {
    private var state: UInt64 = 0x243F6A8885A308D3

    mutating func next() -> UInt64 {
        state &+= 0x9E3779B97F4A7C15
        var bits = state
        bits = (bits ^ (bits >> 30)) &* 0xBF58476D1CE4E5B9
        bits = (bits ^ (bits >> 27)) &* 0x94D049BB133111EB
        return bits ^ (bits >> 31)
    }
}
