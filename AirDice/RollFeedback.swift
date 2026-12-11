import AVFoundation
import CoreHaptics
import Foundation
import UIKit

@MainActor
final class RollFeedback {
    enum Cue: Hashable, CaseIterable {
        case rattle, start, result, celebration

        var notes: [(frequency: Double, start: Double)] {
            switch self {
            case .rattle: [(730, 0.01), (1_180, 0.052), (890, 0.121), (620, 0.178),
                           (1_090, 0.218), (810, 0.306), (1_220, 0.342), (700, 0.401)]
            case .start: [(780, 0), (510, 0.044)]
            case .result: [(260, 0), (520, 0.065)]
            case .celebration: [(392, 0), (523.25, 0.065), (659.25, 0.13), (783.99, 0.20)]
            }
        }
    }

    private var audio: [Cue: AVAudioPlayer] = [:]
    private var engine: CHHapticEngine?
    private var speakerSessionActive = false

    func play(_ cue: Cue, sound: Bool, haptics: Bool) {
        if sound { playSound(cue) }
        if haptics { playHaptics(cue) }
    }

    func setRattling(_ enabled: Bool) {
        if enabled {
            playSound(.rattle)
        } else {
            audio[.rattle]?.stop()
        }
    }

    func prepareSound() {
        guard !speakerSessionActive else { return }
        let session = AVAudioSession.sharedInstance()
        do {
            // Keep the route steady while AirDice is open. The app uses playback only.
            try session.setCategory(.playAndRecord, options: [.defaultToSpeaker, .mixWithOthers])
            try session.setActive(true)
            speakerSessionActive = true
            if !session.currentRoute.outputs.contains(where: { $0.portType == .builtInSpeaker }) {
                try session.overrideOutputAudioPort(.speaker)
            }
            for cue in Cue.allCases {
                if audio[cue] == nil, let player = try? AVAudioPlayer(data: Self.wave(for: cue)) {
                    player.numberOfLoops = cue == .rattle ? -1 : 0
                    audio[cue] = player
                }
                audio[cue]?.prepareToPlay()
            }
            traceAudio("Speaker session ready")
        } catch {
            stopSound()
            try? session.setCategory(.ambient)
            traceAudio("Speaker setup failed: \((error as NSError).domain) \((error as NSError).code)")
        }
    }

    func stopSound() {
        for player in audio.values where player.isPlaying { player.stop() }
        guard speakerSessionActive else { return }
        speakerSessionActive = false
        let session = AVAudioSession.sharedInstance()
        try? session.setActive(false, options: .notifyOthersOnDeactivation)
        try? session.setCategory(.ambient)
    }

    private func playSound(_ cue: Cue) {
        prepareSound()
        guard speakerSessionActive, let player = audio[cue] else { return }

        let session = AVAudioSession.sharedInstance()
        do {
            if !session.currentRoute.outputs.contains(where: { $0.portType == .builtInSpeaker }) {
                try session.overrideOutputAudioPort(.speaker)
            }
        } catch {
            stopSound()
            traceAudio("Speaker setup failed: \((error as NSError).domain) \((error as NSError).code)")
            return
        }

        player.currentTime = 0
        guard player.play() else {
            stopSound()
            return
        }
        traceAudio("\(cue) playing via \(session.currentRoute.outputs.map(\.portType.rawValue).joined(separator: ","))")
    }

    private func traceAudio(_ message: String) {
        #if DEBUG
        guard ProcessInfo.processInfo.arguments.contains("--trace-headphone-motion") else { return }
        FileHandle.standardError.write(Data("AirDice audio: \(message)\n".utf8))
        #endif
    }

    private func playHaptics(_ cue: Cue) {
        guard CHHapticEngine.capabilitiesForHardware().supportsHaptics else { return }
        do {
            if engine == nil {
                engine = try CHHapticEngine()
                engine?.playsHapticsOnly = true
                engine?.isAutoShutdownEnabled = true
            }
            guard let engine else { return }
            try engine.start()
            let count = cue == .celebration ? 3 : 1
            let events = (0..<count).map { index in
                CHHapticEvent(eventType: .hapticTransient, parameters: [
                    CHHapticEventParameter(parameterID: .hapticIntensity, value: cue == .start ? 0.34 : 0.78),
                    CHHapticEventParameter(parameterID: .hapticSharpness, value: 0.46)
                ], relativeTime: Double(index) * 0.085)
            }
            let pattern = try CHHapticPattern(events: events, parameters: [])
            try engine.makePlayer(with: pattern).start(atTime: CHHapticTimeImmediate)
        } catch {
            engine = nil
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
        }
    }

    private static func wave(for cue: Cue) -> Data {
        let rate = 22_050
        let notes = cue.notes
        let impact = cue == .rattle || cue == .start
        let tail = impact ? 0.055 : 0.16
        let count = Int(((notes.last?.start ?? 0) + tail) * Double(rate))
        var data = Data()

        func write<T: FixedWidthInteger>(_ integer: T) {
            var little = integer.littleEndian
            withUnsafeBytes(of: &little) { data.append(contentsOf: $0) }
        }

        data.append(Data("RIFF".utf8))
        write(UInt32(36 + count * 2))
        data.append(Data("WAVEfmt ".utf8))
        write(UInt32(16))
        write(UInt16(1))
        write(UInt16(1))
        write(UInt32(rate))
        write(UInt32(rate * 2))
        write(UInt16(2))
        write(UInt16(16))
        data.append(Data("data".utf8))
        write(UInt32(count * 2))

        for sample in 0..<count {
            let time = Double(sample) / Double(rate)
            let level = notes.reduce(0.0) { sum, note in
                let age = time - note.start
                guard age >= 0, age < tail else { return sum }
                let angle = age * note.frequency * 2 * Double.pi
                let envelope = min(1, age * 450) * exp(-age * (impact ? 85 : 25)) * min(1, (tail - age) * 280)
                return sum + (sin(angle) + 0.33 * sin(2.7 * angle) + (impact ? 0.23 * sin(4.17 * angle) : 0)) * envelope
            }
            write(Int16(max(-1, min(1, level * 0.28)) * 32_767))
        }
        return data
    }
}
