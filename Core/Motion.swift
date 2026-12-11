import Foundation
import simd

struct Vector3: Equatable {
    let x: Double
    let y: Double
    let z: Double

    static let zero = Vector3(x: 0, y: 0, z: 0)
    var magnitude: Double { (x * x + y * y + z * z).squareRoot() }

    func dot(_ other: Self) -> Double {
        x * other.x + y * other.y + z * other.z
    }

    static func + (lhs: Self, rhs: Self) -> Self {
        Self(x: lhs.x + rhs.x, y: lhs.y + rhs.y, z: lhs.z + rhs.z)
    }
}

struct MotionSample {
    enum Source: String {
        case left = "Left earbud"
        case right = "Right earbud"
        case unspecified = "Unspecified headphone sensor"
        case phone = "iPhone"
        case simulated = "Simulator"
    }

    let timestamp: TimeInterval
    let acceleration: Vector3
    let rotation: Vector3
    let attitude: Vector3
    let orientation: simd_quatf
    let gravity: Vector3
    let source: Source
}

struct MotionPose {
    static let neutral = simd_quatf(ix: 0, iy: 0, iz: 0, r: 1)

    private var reference: simd_quatf?
    private var anchor = Self.neutral
    private(set) var orientation = Self.neutral

    mutating func consume(_ sample: MotionSample, newStream: Bool) {
        if newStream || reference == nil {
            reference = sample.orientation
            anchor = orientation
        }
        guard let reference else { return }
        orientation = simd_normalize(anchor * reference.inverse * sample.orientation)
    }

    mutating func calibrate(_ sample: MotionSample) {
        reference = sample.orientation
        anchor = Self.neutral
        orientation = Self.neutral
    }
}

enum Gesture: String {
    case shake = "Shake"
    case toss = "Toss"
}

struct MotionThresholds: Equatable {
    var sensitivity = 0.55
    var restAcceleration = 0.0
    var restRotation = 0.0
    var tossEnabled = false

    var impulse: Double { max(0.90 - 0.50 * sensitivity, restAcceleration * 3.5) }
    var rotation: Double { max(2.8 - 1.8 * sensitivity, restRotation * 3) }
    var quietAcceleration: Double { max(0.14, restAcceleration * 1.8) }
    var quietRotation: Double { max(0.55, restRotation * 1.8) }

    static let quietTime: TimeInterval = 0.28
    static let releaseQuietTime: TimeInterval = 0.35
    static let shakeWindow: TimeInterval = 0.65
    static let minimumImpulseSpacing: TimeInterval = 0.045
    static let requiredImpulses = 3
    static let maximumSampleGap: TimeInterval = 0.25
    static let minimumFreeFall: TimeInterval = 0.06
    static let maximumFreeFall: TimeInterval = 0.45
    static let freeFallAcceleration = 0.4
}

struct GestureDetector {
    private enum State {
        case waitingForStillness, ready, shaking
    }

    private var state = State.waitingForStillness
    private var latest: MotionSample?
    private var quietSince: TimeInterval?
    private var impulses: [(time: TimeInterval, direction: Vector3)] = []
    private var sawRotation = false
    private var launch: TimeInterval?
    private var freeFall: (start: TimeInterval, lastLowSample: TimeInterval)?

    var isShaking: Bool { state == .shaking }

    mutating func reset() {
        self = Self()
    }

    mutating func consume(_ sample: MotionSample, thresholds t: MotionThresholds) -> Gesture? {
        let time = sample.timestamp
        guard time.isFinite else { return nil }
        if let latest {
            if sample.source != latest.source || time - latest.timestamp > MotionThresholds.maximumSampleGap {
                reset()
            } else if time <= latest.timestamp {
                return nil
            }
        }
        latest = sample

        let acceleration = sample.acceleration.magnitude
        let rotation = sample.rotation.magnitude
        let quiet = acceleration < t.quietAcceleration && rotation < t.quietRotation

        if quiet {
            if quietSince == nil { quietSince = time }
        } else {
            quietSince = nil
        }
        let quietDuration = quietSince.map { time - $0 } ?? 0

        if state == .waitingForStillness {
            if quietDuration >= MotionThresholds.quietTime { state = .ready }
            return nil
        }

        if t.tossEnabled, detectsToss(sample, thresholds: t) {
            return trigger(.toss, at: sample)
        }

        if isShaking {
            if quietDuration >= MotionThresholds.releaseQuietTime {
                return trigger(.shake, at: sample)
            }
            return nil
        }

        if let first = impulses.first,
           time - first.time > MotionThresholds.shakeWindow || quietDuration >= MotionThresholds.quietTime {
            impulses.removeAll(keepingCapacity: true)
            sawRotation = false
        }
        if acceleration >= t.impulse {
            let last = impulses.last
            if last.map({
                time - $0.time >= MotionThresholds.minimumImpulseSpacing &&
                    sample.acceleration.dot($0.direction) < -0.2 * acceleration * $0.direction.magnitude
            }) ?? true {
                impulses.append((time, sample.acceleration))
            }
        }
        if !impulses.isEmpty, rotation >= t.rotation { sawRotation = true }
        if impulses.count >= MotionThresholds.requiredImpulses, sawRotation {
            state = .shaking
        }
        return nil
    }

    private mutating func detectsToss(_ sample: MotionSample, thresholds t: MotionThresholds) -> Bool {
        let time = sample.timestamp
        let totalAcceleration = (sample.gravity + sample.acceleration).magnitude
        if let window = freeFall {
            let duration = time - window.start
            if duration > MotionThresholds.maximumFreeFall {
                freeFall = nil
                launch = nil
            } else if totalAcceleration >= MotionThresholds.freeFallAcceleration {
                freeFall = nil
                launch = nil
                let confirmedLowG = window.lastLowSample - window.start
                return confirmedLowG >= MotionThresholds.minimumFreeFall && totalAcceleration >= 0.65
            } else {
                freeFall?.lastLowSample = time
            }
            return false
        }
        if totalAcceleration < MotionThresholds.freeFallAcceleration,
           let launch, time - launch <= 0.20 {
            freeFall = (time, time)
        } else if sample.acceleration.magnitude >= t.impulse, sample.rotation.magnitude >= t.rotation {
            launch = time
        }
        return false
    }

    private mutating func trigger(_ gesture: Gesture, at sample: MotionSample) -> Gesture {
        reset()
        latest = sample
        // A completed shake already ended with enough stillness to rearm.
        if gesture == .shake { state = .ready }
        return gesture
    }
}

struct MotionCalibration {
    private var start: TimeInterval?
    private var previous: TimeInterval?
    private var source: MotionSample.Source?
    private var readings: [(acceleration: Double, rotation: Double)] = []

    enum Update {
        case collecting
        case finished(acceleration: Double, rotation: Double)
    }

    mutating func consume(_ sample: MotionSample) -> Update {
        let acceleration = sample.acceleration.magnitude
        let rotation = sample.rotation.magnitude
        if acceleration > 0.22 || rotation > 0.8 {
            self = Self()
            return .collecting
        }
        if source != sample.source || previous.map({ sample.timestamp - $0 > 0.25 }) == true {
            self = Self()
        }
        if let previous, sample.timestamp <= previous { return .collecting }
        source = sample.source
        previous = sample.timestamp
        if start == nil { start = sample.timestamp }
        readings.append((acceleration, rotation))
        guard let start, sample.timestamp - start >= 1.25, readings.count >= 12 else { return .collecting }
        let index = (readings.count - 1) * 9 / 10
        return .finished(
            acceleration: readings.map(\.acceleration).sorted()[index],
            rotation: readings.map(\.rotation).sorted()[index]
        )
    }
}
