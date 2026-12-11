import SwiftUI

struct BoardView: View {
    @Bindable var model: AirDiceModel
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var sheet: Panel?

    private enum Panel: String, Identifiable {
        case motionSetup, settings, diagnostics, game
        var id: Self { self }
    }

    var body: some View {
        GeometryReader { bounds in
            ScrollView {
                VStack(spacing: 18) {
                    header
                    modes
                    board(height: min(370, max(208, bounds.size.height * 0.395)))
                    actions
                }
                .frame(maxWidth: 640)
                .padding(.horizontal, 21)
                .padding(.top, 12)
                .padding(.bottom, 18)
                .frame(maxWidth: .infinity)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
        .background {
            RadialGradient(colors: [Color(red: 0.086, green: 0.142, blue: 0.174), .airBackground],
                           center: .top, startRadius: 12, endRadius: 470)
            .ignoresSafeArea()
        }
        .onAppear {
            if model.needsMotionSetup { open(.motionSetup) }
        }
        .sheet(item: $sheet, onDismiss: {
            model.settingsOpen = false
            if model.needsMotionSetup { model.useTapToRoll() }
        }) { panel in
            NavigationStack {
                switch panel {
                case .motionSetup: MotionSetupView(model: model)
                case .settings: SettingsView(model: model)
                case .diagnostics: DiagnosticsView(model: model)
                case .game: GameSetupView(model: model)
                }
            }
            .tint(.airAccent)
        }
    }

    private var header: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 5) {
                Text("AirDice")
                    .font(.system(.largeTitle, design: .rounded, weight: .bold))
                    .tracking(-1.3)
                    .accessibilityAddTraits(.isHeader)
                Button {
                    open(.motionSetup)
                } label: {
                    HStack(spacing: 6) {
                        Circle()
                            .fill(model.boardStatus.isLive ? Color.airAccent : Color.secondary)
                            .frame(width: 6, height: 6)
                            .accessibilityHidden(true)
                        Text(model.motionEnabled ? model.boardStatus.boardLabel : "Set up motion")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(model.boardStatus.isLive ? Color.secondary : .airAccent)
                    }
                    .padding(.vertical, 4)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityHint("Opens motion setup")
                .disabled(model.phase.isBusy)
            }
            Spacer(minLength: 0)
            toolbarButton("Diagnostics", icon: "waveform.path") { open(.diagnostics) }
            toolbarButton("Settings", icon: "gearshape") { open(.settings) }
                .disabled(model.phase.isBusy)
        }
    }

    private var modes: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 4) {
                ForEach(GameMode.allCases) { mode in
                    Button {
                        model.selectMode(mode)
                    } label: {
                        Text(mode.rawValue)
                            .font(.subheadline.weight(.semibold))
                            .fixedSize(horizontal: true, vertical: false)
                            .padding(.horizontal, 14)
                            .frame(minHeight: 44)
                            .frame(maxWidth: .infinity)
                            .foregroundStyle(mode == model.mode ? Color.airBackground : .secondary)
                            .background {
                                if mode == model.mode { Capsule().fill(Color.airAccent) }
                            }
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(mode.title)
                    .accessibilityAddTraits(mode == model.mode ? .isSelected : [])
                }
            }
            .padding(4)
            .frame(minWidth: typeSize.isAccessibilitySize ? nil : 310)
        }
        .scrollIndicators(.hidden)
        .frame(maxWidth: .infinity)
        .background(.black.opacity(0.29), in: Capsule())
        .overlay { Capsule().strokeBorder(.white.opacity(0.08)) }
        .disabled(model.phase.isBusy)
    }

    private func board(height: CGFloat) -> some View {
        VStack(spacing: 0) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(model.mode.title)
                        .font(.system(.title3, design: .rounded, weight: .bold))
                        .accessibilityAddTraits(.isHeader)
                    Text(boardSubtitle)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Button {
                    open(.game)
                } label: {
                    Image(systemName: "slider.horizontal.3")
                        .font(.body.weight(.medium))
                        .frame(width: 44, height: 44)
                        .background(.white.opacity(0.065), in: Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Configure \(model.mode.title)")
                .disabled(model.phase.isBusy)
            }
            .padding(.horizontal, 17)
            .padding(.top, 16)

            if model.mode == .duel { duelScore }

            ZStack {
                DiceStage(model: model)
                    .clipShape(.rect(cornerRadius: 16))
                    .padding(.horizontal, 9)
                StageGuides()
                if let roll = model.result, let celebration = model.celebration, !model.reduceMotion {
                    CelebrationView(victory: celebration == "Victory")
                        .id(roll.id)
                }
            }
            .frame(height: model.mode == .duel ? max(184, height - 32) : height)
            .accessibilityHidden(true)

            resultStrip
                .padding(.horizontal, 14)
                .padding(.bottom, 14)
        }
        .background {
            RoundedRectangle(cornerRadius: 28).fill(
                LinearGradient(colors: [.airPanel, .airBackground], startPoint: .topLeading, endPoint: .bottomTrailing)
            )
        }
        .overlay { RoundedRectangle(cornerRadius: 28).strokeBorder(.white.opacity(0.11)).allowsHitTesting(false) }
    }

    private var boardSubtitle: String {
        switch model.mode {
        case .classic: model.preferences.classicCount == 1 ? "One six-sided die" : "Two six-sided dice"
        case .rpg: model.boardDice.map(\.label).joined(separator: " · ")
        case .duel: "First to three round wins"
        case .decision: "\(model.preferences.options.count) options"
        }
    }

    private var duelScore: some View {
        HStack(spacing: 8) {
            ForEach(0..<2) { index in
                let current = model.duel.winner.map { $0 == index } ?? (model.duel.turn == index)
                HStack(spacing: 8) {
                    VStack(alignment: .leading, spacing: 1) {
                        Text(model.playerName(index)).font(.caption.weight(.semibold)).lineLimit(1)
                        if let total = model.duel.totals[index] {
                            Text("Rolled \(total)").font(.caption2).foregroundStyle(.secondary)
                        }
                    }
                    Spacer(minLength: 2)
                    Text("\(model.duel.wins[index])")
                        .font(.system(.title3, design: .monospaced, weight: .bold))
                        .foregroundStyle(current ? Color.airAccent : .secondary)
                }
                .padding(9)
                .background(.white.opacity(current ? 0.09 : 0.04), in: RoundedRectangle(cornerRadius: 13))
                .accessibilityElement(children: .combine)
                .accessibilityValue("\(model.duel.wins[index]) rounds won")
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 9)
    }

    @ViewBuilder private var resultStrip: some View {
        VStack(alignment: .leading, spacing: 4) {
            if let result = model.result {
                if let choice = result.choice {
                    Text("Selected option").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                    Text(choice)
                        .font(.system(.title2, design: .rounded, weight: .bold))
                        .fixedSize(horizontal: false, vertical: true)
                        .foregroundStyle(Color.airAccent)
                } else {
                    HStack(alignment: .center, spacing: 12) {
                        VStack(alignment: .leading, spacing: 5) {
                            if let celebration = model.celebration {
                                Label(celebration, systemImage: celebration == "Victory" ? "trophy.fill" : "sparkles")
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(Color.airAccent)
                            } else {
                                Text("Roll result").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                            }
                            if model.mode == .duel, let message = model.duelMessage {
                                Text(message).font(.subheadline.weight(.semibold)).fixedSize(horizontal: false, vertical: true)
                            }
                            Text(result.dice.map { model.mode == .rpg ? "\($0.die.label) \($0.value)" : "\($0.value)" }.joined(separator: "  +  "))
                                .font(.subheadline.monospacedDigit())
                                .foregroundStyle(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        Spacer(minLength: 0)
                        VStack(spacing: 0) {
                            Text("Total").font(.caption2).foregroundStyle(.secondary)
                            Text("\(result.total)")
                                .font(.system(.largeTitle, design: .rounded, weight: .bold))
                                .monospacedDigit()
                                .foregroundStyle(Color.airAccent)
                        }
                        .accessibilityElement(children: .combine)
                    }
                }
            } else {
                Text(resultTitle).font(.system(.headline, design: .rounded, weight: .semibold))
                Text(resultHint).font(.footnote).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(minHeight: 57, alignment: .leading)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 13)
        .padding(.vertical, 8)
        .background(.black.opacity(0.27), in: RoundedRectangle(cornerRadius: 16))
    }

    private var resultTitle: String {
        if model.phase.isBusy { return model.phase == .settling ? "Settling…" : "Rolling…" }
        if model.phase == .shaking { return "Shaking…" }
        if model.mode == .decision && model.preferences.options.isEmpty { return "Add your options" }
        return model.mode == .duel ? "\(model.playerName(model.duel.turn))’s turn" : "Ready to \(model.mode == .decision ? "choose" : "roll")"
    }

    private var resultHint: String {
        if model.phase.isBusy { return "The result will appear here." }
        if model.phase == .shaking {
            return model.mode == .decision ? "Hold still to choose." : "Hold still to roll."
        }
        if model.mode == .decision && model.preferences.options.isEmpty { return "Enter the choices you want AirDice to pick from." }
        if model.motionInput == .phone {
            return model.boardStatus.isLive ? "Shake your iPhone in your hand, then hold it still." : "Use the button below to roll."
        }
        if model.boardStatus.isLive { return "Shake the active earbud, then hold it still." }
        if model.status == .noData {
            return "For AirPods in your hand, turn off Automatic Ear Detection in iPhone Settings."
        }
        if !model.motionEnabled { return "Tap below, or set up motion at the top of the board." }
        return "Connect headphones with motion or tap below."
    }

    private var actions: some View {
        VStack(spacing: 9) {
            Button {
                if model.mode == .duel && model.duel.winner != nil {
                    model.newDuel()
                } else if model.mode == .decision && model.preferences.options.isEmpty {
                    open(.game)
                } else {
                    model.manualRoll()
                }
            } label: {
                Label(actionTitle, systemImage: actionIcon)
                    .font(.system(.headline, design: .rounded, weight: .bold))
                    .frame(minHeight: 54)
                    .frame(maxWidth: .infinity)
                    .foregroundStyle(Color.airBackground)
                    .background(Color.airAccent.opacity(model.phase.isBusy || model.isCalibrating ? 0.48 : 1), in: RoundedRectangle(cornerRadius: 18))
            }
            .buttonStyle(.plain)
            .disabled(model.phase.isBusy || model.isCalibrating)
            #if targetEnvironment(simulator)
            Button("Simulate shake", systemImage: "waveform.path") { model.simulateShake() }
                .font(.footnote.weight(.semibold))
                .tint(.airAccent)
                .disabled(!model.canRoll)
            #endif
            modeGuide
        }
    }

    @ViewBuilder private var modeGuide: some View {
        switch model.mode {
        case .classic: EmptyView()
        case .duel:
            modeGuide("Take turns. Highest roll wins the round. First to three wins.", setup: "Player names")
        case .rpg:
            modeGuide("Mix dice used in role-playing games. A D20 has 20 sides.", setup: "Choose dice")
        case .decision:
            modeGuide("AirDice picks one of your options at random.",
                      setup: model.preferences.options.isEmpty ? nil : "Edit options")
        }
    }

    private func modeGuide(_ description: LocalizedStringKey, setup: LocalizedStringKey?) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(description)
                .font(.footnote)
                .foregroundStyle(.secondary)
            if let setup {
                Button(setup) { open(.game) }
                    .font(.subheadline.weight(.semibold))
                    .tint(.airAccent)
                    .disabled(model.phase.isBusy)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 4)
        .padding(.top, 3)
    }

    private var actionTitle: String {
        if model.mode == .duel && model.duel.winner != nil { return "New Duel" }
        if model.mode == .decision { return model.preferences.options.isEmpty ? "Add options" : "Tap to choose" }
        return "Tap to roll"
    }

    private var actionIcon: String {
        if model.mode == .duel && model.duel.winner != nil { return "arrow.counterclockwise" }
        if model.mode == .decision && model.preferences.options.isEmpty { return "plus" }
        return model.mode == .decision ? "shuffle" : "dice"
    }

    private func toolbarButton(_ label: String, icon: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 17, weight: .medium))
                .frame(width: 44, height: 44)
                .background(.white.opacity(0.075), in: Circle())
                .overlay { Circle().strokeBorder(.white.opacity(0.09)) }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }

    private func open(_ panel: Panel) {
        model.settingsOpen = panel != .diagnostics
        sheet = panel
    }
}

private struct StageGuides: View {
    var body: some View {
        Canvas { context, size in
            let center = CGPoint(x: size.width / 2, y: size.height * 0.66)
            let radius = size.width * 0.38
            for index in 1...3 {
                let r = radius * (0.56 + Double(index) * 0.18)
                let ring = Path(ellipseIn: CGRect(x: center.x - r, y: center.y - r * 0.26,
                                                     width: r * 2, height: r * 0.52))
                context.stroke(ring, with: .color(.white.opacity(0.07)), lineWidth: 1)
            }
            var corners = Path()
            for x in [CGFloat(20), size.width - 20] {
                for y in [CGFloat(22), size.height - 22] {
                    let dx: CGFloat = x < center.x ? 13 : -13
                    let dy: CGFloat = y < center.y ? 13 : -13
                    corners.move(to: CGPoint(x: x + dx, y: y))
                    corners.addLine(to: CGPoint(x: x, y: y))
                    corners.addLine(to: CGPoint(x: x, y: y + dy))
                }
            }
            context.stroke(corners, with: .color(.white.opacity(0.15)), style: StrokeStyle(lineWidth: 1, lineCap: .round))
        }
        .allowsHitTesting(false)
    }
}

private struct CelebrationView: View {
    let victory: Bool
    @State private var expanded = false

    var body: some View {
        GeometryReader { bounds in
            ForEach(0..<(victory ? 28 : 16), id: \.self) { index in
                let angle = Double(index) * .pi * 0.76393
                let distance = min(bounds.size.width, bounds.size.height) * (0.26 + Double(index % 6) * 0.048)
                Capsule()
                    .fill(index.isMultiple(of: 3) ? Color.white : .airAccent)
                    .frame(width: index.isMultiple(of: 2) ? 4 : 6, height: 10)
                    .rotationEffect(.radians(angle + .pi / 2))
                    .opacity(expanded ? 0 : 0.94)
                    .position(x: bounds.size.width / 2 + (expanded ? cos(angle) * distance : 0),
                              y: bounds.size.height / 2 + (expanded ? sin(angle) * distance : 0))
            }
        }
        .allowsHitTesting(false)
        .onAppear { withAnimation(.easeOut(duration: 0.8)) { expanded = true } }
    }
}
