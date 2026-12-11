import CoreMotion
import Foundation
import simd
#if DEBUG
import AVFoundation
#endif

enum MotionInput: String, Codable, CaseIterable, Identifiable {
    case headphones = "Headphones"
    case phone = "iPhone"

    var id: Self { self }
}

enum MotionStatus: String {
    case inactive = "Motion paused"
    case searching = "AirPods not detected"
    case waiting = "Waiting for motion"
    case streaming = "AirPods live"
    case noData = "AirPods motion interrupted"
    case denied = "Motion access denied"
    case restricted = "Motion access restricted"
    case phoneLive = "iPhone motion live"
    case phoneUnavailable = "iPhone motion unavailable"
    case simulated = "Simulator motion"

    var isLive: Bool { self == .streaming || self == .phoneLive || self == .simulated }

    var boardLabel: String {
        switch self {
        case .streaming: "AirPods connected"
        case .searching: "No headphone motion"
        default: rawValue
        }
    }

    var hint: String {
        switch self {
        case .inactive: "Motion resumes when AirDice is open."
        case .searching: "Connect motion-compatible AirPods to this iPhone and try wearing both earbuds."
        case .waiting: "Waiting for a motion sample. Check that the earbuds are connected and allow Motion & Fitness if prompted."
        case .streaming: "Gently shake the earbud listed as the sensor source, then hold it still to roll."
        case .noData: "For AirPods used in your hand, turn off Automatic Ear Detection in the iPhone’s AirPods settings."
        case .denied: "Allow Motion & Fitness access in Settings to use AirPods."
        case .restricted: "Motion access is restricted on this device. You can still tap to roll."
        case .phoneLive: "Gently shake the iPhone in your hand, then hold it still to roll."
        case .phoneUnavailable: "The iPhone’s motion sensor is unavailable. You can still tap to roll."
        case .simulated: "Simulator input generates a labeled motion sequence."
        }
    }
}

@MainActor
protocol MotionProvider: AnyObject {
    var onStatus: ((MotionStatus) -> Void)? { get set }
    var onSample: ((MotionSample) -> Void)? { get set }
    func start()
    func stop()
}

@MainActor
final class HeadphoneProvider: NSObject, MotionProvider, CMHeadphoneMotionManagerDelegate {
    var onStatus: ((MotionStatus) -> Void)?
    var onSample: ((MotionSample) -> Void)?

    private let manager = CMHeadphoneMotionManager()
    private var watchdog: Task<Void, Never>?
    private var streamID = UUID()
    private var lastSampleAt: TimeInterval?
    private var lastAttemptAt: TimeInterval?
    private var status: MotionStatus = .inactive {
        didSet {
            guard oldValue != status else { return }
            onStatus?(status)
            trace(status.rawValue)
        }
    }

    override init() {
        super.init()
        manager.delegate = self
    }

    func start() {
        guard watchdog == nil else { return }
        manager.startConnectionStatusUpdates()
        refresh()
        watchdog = Task { [weak self] in
            while !Task.isCancelled {
                do { try await Task.sleep(for: .seconds(1)) } catch { return }
                self?.refresh()
            }
        }
    }

    func stop() {
        watchdog?.cancel()
        watchdog = nil
        stopStreaming()
        manager.stopConnectionStatusUpdates()
        status = .inactive
    }

    nonisolated func headphoneMotionManagerDidConnect(_ manager: CMHeadphoneMotionManager) {
        Task { @MainActor [weak self] in
            guard let self, self.watchdog != nil else { return }
            self.trace("Headphone motion connected")
            self.refresh()
        }
    }

    nonisolated func headphoneMotionManagerDidDisconnect(_ manager: CMHeadphoneMotionManager) {
        Task { @MainActor [weak self] in
            guard let self, self.watchdog != nil else { return }
            self.trace("Headphone motion disconnected")
            // Core Motion can hand off the stream to the other earbud.
            self.refresh()
        }
    }

    private func refresh() {
        switch CMHeadphoneMotionManager.authorizationStatus() {
        case .denied:
            stopStreaming()
            status = .denied
            return
        case .restricted:
            stopStreaming()
            status = .restricted
            return
        default: break
        }

        let now = ProcessInfo.processInfo.systemUptime
        // Keep the stream alive during brief availability changes between earbuds.
        if let lastSampleAt, now - lastSampleAt < 2.5 { return }

        guard manager.isDeviceMotionAvailable else {
            let interrupted = lastAttemptAt != nil || status == .noData
            stopStreaming()
            status = interrupted ? .noData : .searching
            return
        }

        // Give Core Motion time to finish routing the stream and show any permission prompt.
        if let lastAttemptAt, now - (lastSampleAt ?? lastAttemptAt) < 10 {
            if lastSampleAt != nil { status = .noData }
            return
        }
        let retrying = lastAttemptAt != nil || status == .noData
        stopStreaming()
        lastAttemptAt = now
        status = retrying ? .noData : .waiting
        let id = streamID
        manager.startDeviceMotionUpdates(to: .main) { [weak self] motion, error in
            MainActor.assumeIsolated {
                guard let self, id == self.streamID else { return }
                if let motion {
                    self.receive(motion)
                } else if let error = error as NSError? {
                    self.trace("Core Motion error \(error.domain) \(error.code)")
                    switch CMHeadphoneMotionManager.authorizationStatus() {
                    case .denied: self.status = .denied
                    case .restricted: self.status = .restricted
                    default: self.status = .noData
                    }
                }
            }
        }
        trace("Requested device-motion updates")
    }

    private func stopStreaming() {
        streamID = UUID()
        if manager.isDeviceMotionActive { manager.stopDeviceMotionUpdates() }
        lastSampleAt = nil
        lastAttemptAt = nil
    }

    private func receive(_ motion: CMDeviceMotion) {
        let source: MotionSample.Source
        switch motion.sensorLocation {
        case .headphoneLeft: source = .left
        case .headphoneRight: source = .right
        default: source = .unspecified
        }
        if lastSampleAt == nil { trace("First headphone sample from \(source.rawValue)") }
        lastSampleAt = ProcessInfo.processInfo.systemUptime
        status = .streaming
        onSample?(MotionSample(motion, source: source))
    }

    private func trace(_ message: String) {
        #if DEBUG
        guard ProcessInfo.processInfo.arguments.contains("--trace-headphone-motion") else { return }
        let route = AVAudioSession.sharedInstance().currentRoute.outputs.map(\.portType.rawValue).joined(separator: ",")
        let permission = CMHeadphoneMotionManager.authorizationStatus().rawValue
        let state = "permission=\(permission), available=\(manager.isDeviceMotionAvailable), active=\(manager.isDeviceMotionActive), route=\(route)"
        FileHandle.standardError.write(Data("AirDice motion: \(message) [\(state)]\n".utf8))
        #endif
    }
}

@MainActor
final class PhoneMotionProvider: MotionProvider {
    var onStatus: ((MotionStatus) -> Void)?
    var onSample: ((MotionSample) -> Void)?

    private let manager = CMMotionManager()
    private var live = false
    private var generation = 0

    func start() {
        guard !manager.isDeviceMotionActive else { return }
        guard manager.isDeviceMotionAvailable else {
            onStatus?(.phoneUnavailable)
            return
        }
        manager.deviceMotionUpdateInterval = 0.02
        generation += 1
        let current = generation
        manager.startDeviceMotionUpdates(to: .main) { [weak self] motion, error in
            MainActor.assumeIsolated {
                guard let self, current == self.generation else { return }
                if let motion {
                    if !self.live {
                        self.live = true
                        self.onStatus?(.phoneLive)
                    }
                    self.onSample?(MotionSample(motion, source: .phone))
                } else if error != nil {
                    self.stop()
                    self.onStatus?(.phoneUnavailable)
                }
            }
        }
    }

    func stop() {
        generation += 1
        manager.stopDeviceMotionUpdates()
        live = false
        onStatus?(.inactive)
    }
}

private extension MotionSample {
    init(_ motion: CMDeviceMotion, source: Source) {
        let acceleration = motion.userAcceleration
        let rotation = motion.rotationRate
        let attitude = motion.attitude
        let quaternion = attitude.quaternion
        let gravity = motion.gravity
        self.init(
            timestamp: motion.timestamp,
            acceleration: Vector3(x: acceleration.x, y: acceleration.y, z: acceleration.z),
            rotation: Vector3(x: rotation.x, y: rotation.y, z: rotation.z),
            attitude: Vector3(x: attitude.roll, y: attitude.pitch, z: attitude.yaw),
            orientation: simd_quatf(ix: Float(quaternion.x), iy: Float(quaternion.y),
                                    iz: Float(quaternion.z), r: Float(quaternion.w)),
            gravity: Vector3(x: gravity.x, y: gravity.y, z: gravity.z),
            source: source
        )
    }
}

#if targetEnvironment(simulator)
@MainActor
final class SimulatedMotionProvider: MotionProvider {
    var onStatus: ((MotionStatus) -> Void)?
    var onSample: ((MotionSample) -> Void)?
    private var clock: Task<Void, Never>?
    private var tick = 0
    private var gestureAt: Int?
    private var angle: Float = 0

    func start() {
        guard clock == nil else { return }
        onStatus?(.simulated)
        clock = Task { [weak self] in
            while !Task.isCancelled {
                self?.step()
                do { try await Task.sleep(for: .milliseconds(20)) } catch { return }
            }
        }
    }

    func stop() {
        clock?.cancel()
        clock = nil
        gestureAt = nil
        onStatus?(.inactive)
    }

    func shake() {
        if gestureAt == nil { gestureAt = tick + 20 }
    }

    private func step() {
        tick += 1
        var pulse = 0.0
        var spin = 0.0
        if let gestureAt {
            switch tick - gestureAt {
            case 0...2, 10...12: pulse = 1.18
            case 5...7: pulse = -1.18
            case 13...: self.gestureAt = nil
            default: break
            }
            if (0...12).contains(tick - gestureAt) { spin = 14 }
        }
        angle = (angle + Float(spin) * 0.02).truncatingRemainder(dividingBy: 2 * .pi)
        onSample?(MotionSample(
            timestamp: Double(tick) * 0.02,
            acceleration: Vector3(x: pulse, y: 0.018, z: 0.009),
            rotation: Vector3(x: 0.025, y: spin, z: 0),
            attitude: Vector3(x: 0, y: Double(angle), z: 0),
            orientation: simd_quatf(angle: angle, axis: SIMD3(0, 1, 0)),
            gravity: Vector3(x: 0, y: -1, z: 0),
            source: .simulated
        ))
    }
}
#endif
