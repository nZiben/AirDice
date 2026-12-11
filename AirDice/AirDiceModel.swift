import Foundation
import Observation
import simd
import SwiftUI
import UIKit

struct Preferences: Codable {
    var sound = true
    var haptics = true
    var sensitivity = 0.55
    var toss = false
    var motionInput: MotionInput?
    var motionEnabled: Bool?
    var classicCount = 2
    var rpgDice: [Die] = [.d20, .d6]
    var players = ["Player 1", "Player 2"]
    var options: [String] = []

    static func load() -> Self {
        guard let data = UserDefaults.standard.data(forKey: "airdice.preferences"),
              var saved = try? JSONDecoder().decode(Self.self, from: data) else { return Self() }
        saved.classicCount = min(2, max(1, saved.classicCount))
        saved.sensitivity = min(1, max(0, saved.sensitivity))
        saved.rpgDice = Array(saved.rpgDice.prefix(6))
        if saved.rpgDice.isEmpty { saved.rpgDice = [.d20] }
        if saved.players.count != 2 { saved.players = ["Player 1", "Player 2"] }
        return saved
    }

    func save() {
        if let data = try? JSONEncoder().encode(self) {
            UserDefaults.standard.set(data, forKey: "airdice.preferences")
        }
    }
}

enum RollPhase: String {
    case idle = "Idle"
    case shaking = "Shaking"
    case movement = "Movement detected"
    case rolling = "Rolling"
    case settling = "Settling"
    case result = "Result"
    case ready = "Ready"

    var isBusy: Bool { self == .movement || self == .rolling || self == .settling }
}

struct Roll {
    let id = UUID()
    let dice: [DieResult]
    let choice: String?
    let startingPose: simd_quatf
    var total: Int { dice.reduce(0) { $0 + $1.value } }
}

struct MotionReadout {
    var sample: MotionSample?
    var frequency = 0.0
}

@MainActor @Observable
final class AirDiceModel {
    var preferences: Preferences {
        didSet {
            preferences.save()
            if oldValue.sensitivity != preferences.sensitivity || oldValue.toss != preferences.toss { cancelGesture() }
            if (oldValue.motionInput ?? .headphones) != motionInput {
                changeMotionInput()
            } else if isActive, oldValue.motionEnabled != preferences.motionEnabled {
                if motionEnabled { provider.start() } else { provider.stop() }
            }
            if isActive, oldValue.sound != preferences.sound {
                if preferences.sound { feedback.prepareSound() } else { feedback.stopSound() }
            }
        }
    }
    var mode: GameMode = .classic
    var phase = RollPhase.idle {
        didSet {
            guard (oldValue == .shaking) != (phase == .shaking) else { return }
            feedback.setRattling(phase == .shaking && preferences.sound && isActive)
        }
    }
    var status = MotionStatus.inactive
    private(set) var boardStatus = MotionStatus.inactive
    var roll: Roll?
    var duel = Duel()
    var duelMessage: String?
    var celebration: String?
    var readout = MotionReadout()
    var gestureLog: [String] = []
    var calibrationMessage = "Place the active earbud or iPhone flat and keep it still for about two seconds."
    var isCalibrating = false
    var settingsOpen = false {
        didSet { if settingsOpen { cancelGesture() } }
    }
    var reduceMotion = false
    private(set) var motionPose = MotionPose()

    @ObservationIgnored private var detector = GestureDetector()
    @ObservationIgnored private var isActive = false
    @ObservationIgnored private var boardStatusDelay: Task<Void, Never>?
    @ObservationIgnored private var calibration: MotionCalibration?
    @ObservationIgnored private var calibrationTask: Task<Void, Never>?
    @ObservationIgnored private var restBySource: [MotionSample.Source: (Double, Double)] = [:]
    @ObservationIgnored private var source: MotionSample.Source?
    @ObservationIgnored private var lastTimestamp: TimeInterval?
    @ObservationIgnored private var lastReadout: TimeInterval?
    @ObservationIgnored private var frequency = 0.0
    @ObservationIgnored private var feedback = RollFeedback()

    @ObservationIgnored private var provider: any MotionProvider

    init() {
        let saved = Preferences.load()
        preferences = saved
        provider = Self.makeProvider(for: saved.motionInput ?? .headphones)
        connectProvider()
    }

    private static func makeProvider(for input: MotionInput) -> any MotionProvider {
        #if targetEnvironment(simulator)
        return SimulatedMotionProvider()
        #else
        switch input {
        case .headphones: return HeadphoneProvider()
        case .phone: return PhoneMotionProvider()
        }
        #endif
    }

    private func connectProvider() {
        provider.onSample = { [weak self] in self?.receive($0) }
        provider.onStatus = { [weak self] in self?.updateStatus($0) }
    }

    private func changeMotionInput() {
        provider.stop()
        provider = Self.makeProvider(for: motionInput)
        connectProvider()
        motionPose = MotionPose()
        calibrationMessage = "Place the active earbud or iPhone flat and keep it still for about two seconds."
        if isActive, motionEnabled { provider.start() }
    }

    var needsMotionSetup: Bool { preferences.motionEnabled == nil }
    var motionEnabled: Bool { preferences.motionEnabled == true }

    var motionInput: MotionInput {
        get { preferences.motionInput ?? .headphones }
        set {
            var updated = preferences
            updated.motionInput = newValue
            updated.motionEnabled = true
            preferences = updated
        }
    }

    func useTapToRoll() {
        preferences.motionEnabled = false
    }

    private var tossEnabled: Bool { motionInput == .headphones && preferences.toss }

    var thresholds: MotionThresholds {
        // Diagnostics observe the sampled source while the hot path keeps it private.
        let rest = (readout.sample?.source ?? source).flatMap { restBySource[$0] } ?? (0, 0)
        return MotionThresholds(sensitivity: preferences.sensitivity, restAcceleration: rest.0,
                                restRotation: rest.1, tossEnabled: tossEnabled)
    }

    var boardDice: [Die] {
        switch mode {
        case .classic: Array(repeating: .d6, count: preferences.classicCount)
        case .rpg: preferences.rpgDice
        case .duel: [.d6, .d6]
        case .decision: [.d6]
        }
    }

    var result: Roll? { phase.isBusy || phase == .shaking ? nil : roll }

    var canRoll: Bool {
        !phase.isBusy && !isCalibrating && duelIsPlayable && (mode != .decision || !preferences.options.isEmpty)
    }

    var canCalibrate: Bool { status.isLive }

    private var duelIsPlayable: Bool { mode != .duel || duel.winner == nil }

    func playerName(_ index: Int) -> String {
        let value = preferences.players[index].trimmingCharacters(in: .whitespacesAndNewlines)
        return value.isEmpty ? "Player \(index + 1)" : value
    }

    func setActive(_ active: Bool) {
        isActive = active
        if active {
            if preferences.sound { feedback.prepareSound() }
            if motionEnabled { provider.start() }
            if phase == .idle { phase = .ready }
        } else {
            provider.stop()
            feedback.stopSound()
            if !phase.isBusy, roll == nil { phase = .idle }
        }
    }

    func selectMode(_ mode: GameMode) {
        guard self.mode != mode, !phase.isBusy else { return }
        self.mode = mode
        clearBoard()
    }

    func clearBoard() {
        roll = nil
        if phase != .idle { phase = .ready }
        celebration = nil
        detector.reset()
    }

    func newDuel() {
        duel = Duel()
        duelMessage = nil
        clearBoard()
    }

    func calibrate() {
        guard canCalibrate, !phase.isBusy, !isCalibrating else { return }
        cancelGesture()
        calibration = MotionCalibration()
        isCalibrating = true
        calibrationMessage = "Keep the active motion source flat and still…"
        calibrationTask = Task { [weak self] in
            do { try await Task.sleep(for: .seconds(5)) } catch { return }
            self?.endCalibration("No steady motion window found. Hold still and try again.")
        }
    }

    #if targetEnvironment(simulator)
    func simulateShake() {
        if !motionEnabled { motionInput = .headphones }
        (provider as? SimulatedMotionProvider)?.shake()
    }
    #endif

    func manualRoll() { beginRoll(gesture: nil) }

    private func beginRoll(gesture: Gesture?) {
        guard canRoll else { return }
        if gesture != nil, settingsOpen { return }
        if gesture == nil { cancelGesture() }
        var random = SystemRandomNumberGenerator()
        let choice = mode == .decision ? Dice.choose(preferences.options, using: &random) : nil
        let values = mode == .decision ? [] : Dice.roll(boardDice, using: &random)
        let next = Roll(dice: values, choice: choice, startingPose: motionPose.orientation)
        celebration = nil
        roll = next
        phase = .movement
        let reduced = reduceMotion
        feedback.play(.start, sound: preferences.sound, haptics: preferences.haptics)
        Task { [weak self] in
            do {
                try await Task.sleep(for: .milliseconds(reduced ? 20 : 85))
                self?.phase = .rolling
                try await Task.sleep(for: .milliseconds(reduced ? 115 : 530))
                self?.phase = .settling
                try await Task.sleep(for: .milliseconds(reduced ? 65 : 375))
                self?.reveal(next)
                try await Task.sleep(for: .milliseconds(420))
                if self?.roll?.id == next.id { self?.phase = .ready }
            } catch { return }
        }
    }

    private func reveal(_ roll: Roll) {
        if mode == .duel, let outcome = duel.record(roll.total) {
            switch outcome {
            case .firstRoll(let total): duelMessage = "\(playerName(0)) rolled \(total)"
            case .tie(let total): duelMessage = "Tie at \(total) · Replay this round"
            case .roundWinner(let player): duelMessage = "\(playerName(player)) wins the round"
            case .gameWinner(let player):
                duelMessage = "\(playerName(player)) wins the duel!"
                celebration = "Victory"
            }
        }
        if celebration == nil, !roll.dice.isEmpty {
            if roll.dice.allSatisfy({ $0.value == $0.die.rawValue }) {
                celebration = "Maximum roll"
            } else if roll.dice.count == 2, roll.dice[0] == roll.dice[1] {
                celebration = "Doubles"
            }
        }
        withAnimation(reduceMotion ? nil : .easeOut(duration: 0.22)) { phase = .result }
        if isActive {
            feedback.play(celebration == nil ? .result : .celebration, sound: preferences.sound, haptics: preferences.haptics)
        }
        if isActive, UIAccessibility.isVoiceOverRunning {
            let value = roll.choice ?? "Rolled \(roll.total). \(roll.dice.map { "\($0.die.label): \($0.value)" }.joined(separator: ", "))"
            let announcement = [value, mode == .duel ? duelMessage : celebration].compactMap { $0 }.joined(separator: ". ")
            UIAccessibility.post(notification: .announcement, argument: announcement)
        }
    }

    private func updateStatus(_ next: MotionStatus) {
        status = next
        updateBoardStatus(next)
        if !canCalibrate {
            cancelGesture()
            lastTimestamp = nil
            source = nil
            lastReadout = nil
            readout = MotionReadout()
            frequency = 0
            if isCalibrating { endCalibration("Motion was interrupted. Reconnect and try again.") }
        }
    }

    private func updateBoardStatus(_ next: MotionStatus) {
        switch next {
        case .searching, .waiting, .noData:
            guard boardStatus == .streaming else {
                boardStatus = .searching
                return
            }
            guard boardStatusDelay == nil else { return }
            boardStatusDelay = Task { [weak self] in
                do { try await Task.sleep(for: .seconds(3)) } catch { return }
                self?.boardStatus = .searching
                self?.boardStatusDelay = nil
            }
        default:
            boardStatusDelay?.cancel()
            boardStatusDelay = nil
            boardStatus = next
        }
    }

    private func receive(_ sample: MotionSample) {
        let changedSource = source != sample.source
        let dt = lastTimestamp.map { sample.timestamp - $0 }
        if !changedSource, let dt, dt <= 0 { return }
        let newStream = changedSource || dt.map({ $0 > MotionThresholds.maximumSampleGap }) == true
        if newStream {
            frequency = 0
        } else if let dt {
            frequency = frequency == 0 ? 1 / dt : frequency * 0.9 + 0.1 / dt
        }
        source = sample.source
        lastTimestamp = sample.timestamp
        motionPose.consume(sample, newStream: newStream)
        if changedSource || sample.timestamp - (lastReadout ?? -.infinity) >= 0.10 {
            readout = MotionReadout(sample: sample, frequency: frequency)
            lastReadout = sample.timestamp
        }

        if let update = calibration?.consume(sample) {
            if case let .finished(acceleration, rotation) = update {
                restBySource[sample.source] = (acceleration, rotation)
                motionPose.calibrate(sample)
                clearBoard()
                endCalibration("Calibrated for \(sample.source.rawValue.lowercased()).")
            }
            return
        }

        guard canRoll, !settingsOpen else { return }
        let rest = restBySource[sample.source] ?? (0, 0)
        let current = MotionThresholds(sensitivity: preferences.sensitivity, restAcceleration: rest.0,
                                       restRotation: rest.1, tossEnabled: tossEnabled)
        if let gesture = detector.consume(sample, thresholds: current) {
            let label = "\(gesture.rawValue) · \(sample.source.rawValue) · \(sample.timestamp.formatted(.number.precision(.fractionLength(2)))) s"
            gestureLog.insert(label, at: 0)
            if gestureLog.count > 8 { gestureLog.removeLast() }
            beginRoll(gesture: gesture)
        } else if detector.isShaking, phase != .shaking {
            roll = nil
            celebration = nil
            phase = .shaking
        } else if !detector.isShaking, phase == .shaking {
            phase = .ready
        }
    }

    private func cancelGesture() {
        detector.reset()
        if phase == .shaking { phase = .ready }
    }

    private func endCalibration(_ message: String) {
        calibrationTask?.cancel()
        calibrationTask = nil
        calibration = nil
        cancelGesture()
        isCalibrating = false
        calibrationMessage = message
    }
}
