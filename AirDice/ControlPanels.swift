import SwiftUI

struct MotionSetupView: View {
    @Bindable var model: AirDiceModel
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                Image(systemName: "airpodspro")
                    .font(.system(size: 36, weight: .medium))
                    .foregroundStyle(Color.airAccent)
                    .accessibilityHidden(true)
                Text("Shake to roll")
                    .font(.largeTitle.bold())
                    .accessibilityAddTraits(.isHeader)
                Text("Gently shake a compatible AirPod in your hand, then hold it still to roll the dice.")
                    .foregroundStyle(.secondary)

                if model.motionEnabled {
                    VStack(alignment: .leading, spacing: 6) {
                        Label(model.status.boardLabel, systemImage: model.status.isLive ? "checkmark.circle.fill" : "waveform")
                            .font(.headline)
                        if let sample = model.readout.sample {
                            Text(sample.source.rawValue)
                                .font(.subheadline)
                        }
                        Text(model.status.hint)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(16)
                    .background(.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 16))
                    .accessibilityElement(children: .combine)
                } else {
                    Text("Connect your AirPods to this device. Choose Use AirPods, then allow Motion & Fitness if iOS asks.")
                        .foregroundStyle(.secondary)
                }

                if model.status.isLive {
                    primaryButton("Done") { dismiss() }
                } else if model.status == .denied, let url = URL(string: UIApplication.openSettingsURLString) {
                    primaryButton("Open App Settings") { openURL(url) }
                } else if !model.motionEnabled || model.motionInput != .headphones {
                    primaryButton("Use AirPods") { model.motionInput = .headphones }
                }

                if model.motionInput != .phone && !model.status.isLive {
                    Button("Use device motion") { model.motionInput = .phone }
                } else if model.motionInput == .phone && model.status.isLive {
                    Button("Use AirPods") { model.motionInput = .headphones }
                }
                Button("Roll by tapping") {
                    model.useTapToRoll()
                    dismiss()
                }
            }
            .frame(maxWidth: 460, alignment: .leading)
            .padding(24)
            .frame(maxWidth: .infinity)
        }
        .navigationTitle("Motion setup")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() } }
        }
    }

    private func primaryButton(_ title: LocalizedStringKey, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.headline)
                .foregroundStyle(Color.airBackground)
                .frame(maxWidth: .infinity, minHeight: 50)
                .background(Color.airAccent, in: RoundedRectangle(cornerRadius: 14))
        }
        .buttonStyle(.plain)
    }
}

struct SettingsView: View {
    @Bindable var model: AirDiceModel
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        Form {
            Section("Motion") {
                NavigationLink("Set up motion") {
                    MotionSetupView(model: model)
                }
                Picker("Shake with", selection: $model.motionInput) {
                    ForEach(MotionInput.allCases) { input in
                        Text(input.rawValue).tag(input)
                    }
                }
                LabeledContent("Status", value: model.status.rawValue)
                Text(model.status.hint).font(.footnote).foregroundStyle(.secondary)
                if model.status == .denied, let url = URL(string: UIApplication.openSettingsURLString) {
                    Link("Open iPhone Settings", destination: url)
                }
                VStack(alignment: .leading, spacing: 4) {
                    LabeledContent("Shake sensitivity", value: model.preferences.sensitivity.formatted(.percent.precision(.fractionLength(0))))
                    Slider(value: $model.preferences.sensitivity, in: 0...1, step: 0.05) {
                        Text("Shake sensitivity")
                    } minimumValueLabel: {
                        Text("Low").font(.caption)
                    } maximumValueLabel: {
                        Text("High").font(.caption)
                    }
                }
                if model.motionInput == .headphones {
                    Toggle("Experimental soft toss", isOn: $model.preferences.toss)
                    Text("Shake in your hand by default. If you try a toss, gently release the earbud onto a pillow.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                Button(model.isCalibrating ? "Calibrating…" : "Calibrate motion") { model.calibrate() }
                    .disabled(!model.canCalibrate || model.isCalibrating || model.phase.isBusy)
                Text(model.calibrationMessage)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            Section {
                Toggle("Sound effects", isOn: $model.preferences.sound)
                Toggle("Haptics", isOn: $model.preferences.haptics)
            } header: {
                Text("Feedback")
            } footer: {
                Text("Roll sounds use the iPhone speaker, including in Silent Mode.")
            }
            Section("Headphones in hand") {
                Text("For handheld AirPods, open their settings on the iPhone and turn off Automatic Ear Detection. Diagnostics shows which earbud is sending motion.")
                Text("If your headphones don’t supply motion, select iPhone above to shake the phone in your hand, or use Tap to roll.")
            }
            .font(.footnote)
            Section("About") {
                NavigationLink("Privacy Policy") {
                    PrivacyPolicyView()
                }
            }
        }
        .navigationTitle("Settings")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
    }
}

private struct PrivacyPolicyView: View {
    var body: some View {
        List {
            Section("Motion") {
                Text("AirDice uses motion from your active earbud or iPhone to animate the board, detect gestures, and show live diagnostics. Motion samples are processed on your device and are discarded when the session ends. You can turn off Motion & Fitness access in system Settings and still use Tap to roll.")
            }
            Section("Data on your device") {
                Text("AirDice stores your settings, Duel player names, and D-Side options on your device. You can edit or remove names and options in game setup. Deleting the app removes its local data from the device.")
            }
            Section("Data collection") {
                Text("AirDice has no account, advertising, analytics, or tracking. The app does not send motion data, game entries, or preferences to the developer.")
                Text("If you contact support, your email and the details you provide are used to respond. You can use the same contact to ask for your support correspondence to be deleted.")
                if let contact = URL(string: "mailto:sergey.volkov.work@icloud.com") {
                    Link("Email support", destination: contact)
                }
            }
        }
        .navigationTitle("Privacy Policy")
        .navigationBarTitleDisplayMode(.inline)
    }
}

struct DiagnosticsView: View {
    let model: AirDiceModel
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let readout = model.readout
        let thresholds = model.thresholds
        Form {
            Section("Connection") {
                LabeledContent("Status", value: model.status.rawValue)
                LabeledContent("Sensor source", value: readout.sample?.source.rawValue ?? "Waiting for samples")
                LabeledContent("Sampling frequency", value: readout.sample == nil ? "—" : format(readout.frequency) + " Hz")
                LabeledContent("Roll state", value: model.phase.rawValue)
                Text(model.status.hint).font(.footnote).foregroundStyle(.secondary)
                #if targetEnvironment(simulator)
                Button("Simulate shake") { model.simulateShake() }
                #endif
            }
            Section("Live motion") {
                if let sample = readout.sample {
                    vector("Acceleration", sample.acceleration, unit: "g")
                    vector("Rotation rate", sample.rotation, unit: "rad/s")
                    vector("Attitude", sample.attitude, unit: "rad", axes: ["Roll", "Pitch", "Yaw"])
                    LabeledContent("Sensor timestamp", value: format(sample.timestamp) + " s")
                } else {
                    Text("No motion samples").foregroundStyle(.secondary)
                }
            }
            Section("Gesture thresholds") {
                LabeledContent("Shake impulse", value: format(thresholds.impulse) + " g")
                LabeledContent("Rotation gate", value: format(thresholds.rotation) + " rad/s")
                LabeledContent("Impulses required", value: "\(MotionThresholds.requiredImpulses)")
                LabeledContent("Shake window", value: format(MotionThresholds.shakeWindow) + " s")
                LabeledContent("Quiet acceleration", value: format(thresholds.quietAcceleration) + " g")
                LabeledContent("Quiet rotation", value: format(thresholds.quietRotation) + " rad/s")
                LabeledContent("Quiet time to rearm", value: format(MotionThresholds.quietTime) + " s")
                LabeledContent("Pause to release", value: format(MotionThresholds.releaseQuietTime) + " s")
                LabeledContent("Soft toss", value: thresholds.tossEnabled ? "Enabled" : "Off")
                if thresholds.tossEnabled {
                    LabeledContent("Low-g gate", value: format(MotionThresholds.freeFallAcceleration) + " g")
                    LabeledContent("Low-g window", value: "\(format(MotionThresholds.minimumFreeFall))–\(format(MotionThresholds.maximumFreeFall)) s")
                }
            }
            Section("Detected gestures") {
                if model.gestureLog.isEmpty {
                    Text("No gestures detected").foregroundStyle(.secondary)
                }
                ForEach(Array(model.gestureLog.enumerated()), id: \.offset) { _, event in
                    Text(event).font(.footnote.monospacedDigit())
                }
            }
        }
        .navigationTitle("Motion Diagnostics")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
    }

    private func vector(_ title: String, _ value: Vector3, unit: String, axes: [String] = ["X", "Y", "Z"]) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("\(title) (\(unit))")
            Text(zip(axes, [value.x, value.y, value.z]).map { "\($0.0) \(format($0.1))" }.joined(separator: "   "))
                .font(.footnote.monospacedDigit())
                .foregroundStyle(.secondary)
        }
        .accessibilityElement(children: .combine)
    }

    private func format(_ value: Double) -> String {
        value.formatted(.number.precision(.fractionLength(2)))
    }
}

struct GameSetupView: View {
    @Bindable var model: AirDiceModel
    @Environment(\.dismiss) private var dismiss
    @State private var option = ""

    var body: some View {
        Form {
            switch model.mode {
            case .classic: classic
            case .rpg: rpg
            case .duel: duel
            case .decision: decision
            }
        }
        .navigationTitle(model.mode.title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { addOption(); dismiss() } } }
    }

    private var classic: some View {
        Section {
            Picker("Dice", selection: $model.preferences.classicCount) {
                Text("One die").tag(1)
                Text("Two dice").tag(2)
            }
            .pickerStyle(.segmented)
            .onChange(of: model.preferences.classicCount) { model.clearBoard() }
        } footer: {
            Text("Each die rolls independently.")
        }
    }

    private var rpg: some View {
        Section {
            ForEach(Die.allCases) { die in
                let count = model.preferences.rpgDice.filter { $0 == die }.count
                HStack {
                    Text(die.label).fontWeight(.semibold)
                    Spacer()
                    Button("Remove \(die.label)", systemImage: "minus.circle") {
                        if let index = model.preferences.rpgDice.lastIndex(of: die) {
                            model.preferences.rpgDice.remove(at: index)
                            model.clearBoard()
                        }
                    }
                    .disabled(count == 0 || model.preferences.rpgDice.count == 1)
                    .labelStyle(.iconOnly)
                    .frame(minWidth: 40, minHeight: 44)
                    Text("\(count)").monospacedDigit().frame(minWidth: 22)
                        .accessibilityLabel("\(count) \(die.label) dice")
                    Button("Add \(die.label)", systemImage: "plus.circle") {
                        model.preferences.rpgDice.append(die)
                        model.clearBoard()
                    }
                    .disabled(model.preferences.rpgDice.count >= 6)
                    .labelStyle(.iconOnly)
                    .frame(minWidth: 40, minHeight: 44)
                }
                .buttonStyle(.borderless)
            }
        } header: {
            Text("Dice pool")
        } footer: {
            Text("Use + and − to mix up to six dice. \(model.preferences.rpgDice.count) selected.")
        }
    }

    private var duel: some View {
        Group {
            Section("Players") {
                TextField("Player 1", text: $model.preferences.players[0])
                TextField("Player 2", text: $model.preferences.players[1])
            }
            Section {
                Button("Start a new duel", role: .destructive) {
                    model.newDuel()
                    dismiss()
                }
            } footer: {
                Text("Each player rolls two D6. Higher total wins the round. Ties replay. First to three wins.")
            }
        }
    }

    private var decision: some View {
        Group {
            Section("Options") {
                ForEach(Array(model.preferences.options.enumerated()), id: \.offset) { _, value in
                    Text(value)
                }
                .onDelete { offsets in
                    model.preferences.options.remove(atOffsets: offsets)
                    model.clearBoard()
                }
            }
            Section {
                TextField("New option", text: $option)
                    .submitLabel(.done)
                    .onSubmit(addOption)
                Button("Add option", systemImage: "plus.circle", action: addOption)
                    .disabled(cleanOption.isEmpty || isDuplicate)
            } footer: {
                Text(isDuplicate ? "This option is already in the list." : "Swipe left on an option to remove it. Each option has the same chance of being chosen.")
            }
        }
    }

    private var cleanOption: String { option.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var isDuplicate: Bool { model.preferences.options.contains { $0.caseInsensitiveCompare(cleanOption) == .orderedSame } }

    private func addOption() {
        guard model.mode == .decision, !cleanOption.isEmpty, !isDuplicate else { return }
        model.preferences.options.append(cleanOption)
        option = ""
        model.clearBoard()
    }
}
