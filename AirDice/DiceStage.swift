import SceneKit
import SwiftUI
import simd

struct DiceStage: View {
    let model: AirDiceModel

    var body: some View {
        let roll = model.roll
        let reduced = model.reduceMotion
        DiceScene(dice: model.boardDice, decision: model.mode == .decision, roll: roll,
                  reduceMotion: reduced, pose: roll == nil && !reduced ? model.motionPose.orientation : MotionPose.neutral)
    }
}

private struct DiceScene: UIViewRepresentable {
    let dice: [Die]
    let decision: Bool
    let roll: Roll?
    let reduceMotion: Bool
    let pose: simd_quatf

    func makeCoordinator() -> StageRenderer { StageRenderer() }

    func makeUIView(context: Context) -> SCNView {
        let view = SCNView(frame: .zero, options: [
            SCNView.Option.preferredRenderingAPI.rawValue: SCNRenderingAPI.metal.rawValue
        ])
        view.scene = context.coordinator.scene
        view.pointOfView = context.coordinator.camera
        view.backgroundColor = StageRenderer.backdropColor
        view.antialiasingMode = .none
        view.isOpaque = true
        view.isPlaying = true
        view.isUserInteractionEnabled = false
        return view
    }

    func updateUIView(_ view: SCNView, context: Context) {
        context.coordinator.update(dice: dice, decision: decision, roll: roll,
                                   reduced: reduceMotion, pose: pose)
    }
}

@MainActor
final class StageRenderer {
    static let backdropColor = UIColor(red: 0.043, green: 0.069, blue: 0.092, alpha: 1)

    private struct Piece {
        let carrier: SCNNode
        let model: SCNNode
        let shadow: SCNNode
        let position: SIMD3<Float>
        let restOrientation: simd_quatf
    }

    let scene = SCNScene()
    let camera = SCNNode()
    private var pieces: [Piece] = []
    private var dice: [Die] = []
    private var decision = false
    private var rollID: UUID?

    private static let shadowTexture = UIGraphicsImageRenderer(size: CGSize(width: 96, height: 96)).image { context in
        let colors = [UIColor.black.withAlphaComponent(0.86).cgColor, UIColor.clear.cgColor] as CFArray
        guard let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: [0, 1]) else { return }
        let center = CGPoint(x: 48, y: 48)
        context.cgContext.drawRadialGradient(gradient, startCenter: center, startRadius: 3,
                                             endCenter: center, endRadius: 48, options: [])
    }

    init() {
        scene.background.contents = Self.backdropColor
        let lens = SCNCamera()
        lens.usesOrthographicProjection = true
        lens.orthographicScale = 4.7
        camera.camera = lens
        camera.position = SCNVector3(0, 0, 11)
        scene.rootNode.addChildNode(camera)
        addLight(.ambient, color: UIColor(red: 0.66, green: 0.76, blue: 1, alpha: 1), intensity: 580, at: .zero)
        addLight(.omni, color: .white, intensity: 910, at: SIMD3(-3, 5, 6))
        addLight(.omni, color: UIColor(red: 0.43, green: 0.65, blue: 1, alpha: 1), intensity: 460, at: SIMD3(4, -1, 3))
    }

    func update(dice: [Die], decision: Bool, roll: Roll?, reduced: Bool, pose: simd_quatf) {
        if self.dice != dice || self.decision != decision || (roll == nil && rollID != nil) {
            showEarbuds(dice: dice, decision: decision)
        }
        if let roll, rollID != roll.id {
            if rollID != nil { showEarbuds(dice: dice, decision: decision) }
            rollID = roll.id
            for (index, piece) in pieces.enumerated() {
                let geometry = DiceGeometry(die: dice[index], result: roll.dice.indices.contains(index) ? roll.dice[index].value : nil,
                                            decision: decision)
                let initial = piece.restOrientation * roll.startingPose
                animate(piece, toward: geometry, from: initial, index: index, reduced: reduced)
            }
        } else if roll == nil {
            SCNTransaction.begin()
            SCNTransaction.disableActions = true
            for piece in pieces {
                piece.model.simdOrientation = piece.restOrientation * pose
            }
            SCNTransaction.commit()
        }
    }

    private func showEarbuds(dice: [Die], decision: Bool) {
        for piece in pieces {
            piece.carrier.removeAllActions()
            piece.carrier.removeFromParentNode()
            piece.shadow.removeFromParentNode()
        }
        self.dice = dice
        self.decision = decision
        rollID = nil
        pieces = dice.indices.map { index in
            let cols = min(dice.count, 3)
            let row = index / cols
            let rowCount = min(cols, dice.count - row * cols)
            let x = (Float(index % cols) - Float(rowCount - 1) / 2) * 1.53
            let y: Float = dice.count > 3 ? (row == 0 ? 0.87 : -0.85) : 0.03
            let position = SIMD3(x, y, Float(0))

            let carrier = SCNNode()
            carrier.simdPosition = position
            scene.rootNode.addChildNode(carrier)
            let model = SCNNode()
            model.eulerAngles = idleAngles(index)
            model.addChildNode(makeEarbud())
            carrier.addChildNode(model)

            let plane = SCNPlane(width: 1.75, height: 0.63)
            let shade = SCNMaterial()
            shade.lightingModel = .constant
            shade.diffuse.contents = Self.shadowTexture
            shade.writesToDepthBuffer = false
            plane.firstMaterial = shade
            let shadow = SCNNode(geometry: plane)
            shadow.simdPosition = position + SIMD3(0.13, -0.88, -1)
            shadow.opacity = 0.66
            scene.rootNode.addChildNode(shadow)
            return Piece(carrier: carrier, model: model, shadow: shadow, position: position,
                         restOrientation: model.simdOrientation)
        }
    }

    private func animate(_ piece: Piece, toward geometry: DiceGeometry, from initial: simd_quatf,
                         index: Int, reduced: Bool) {
        guard let earbud = piece.model.childNodes.first else { return }
        let die = geometry.node
        let direction: Float = index.isMultiple(of: 2) ? 1 : -1
        piece.model.simdOrientation = initial
        let lean = simd_quatf(angle: -0.25, axis: SIMD3(1, 0, 0)) *
                   simd_quatf(angle: direction * 0.23, axis: SIMD3(0, 1, 0))
        let finish = lean * geometry.resultOrientation
        die.opacity = 0
        die.simdScale = SIMD3(repeating: 0.5)
        piece.model.addChildNode(die)
        let duration = reduced ? 0.16 : 0.98
        let spinTime: Float = 0.62

        // SCNAction evaluates the bounce and rotation on the same clock.
        piece.carrier.runAction(.sequence([
            .customAction(duration: duration) { node, elapsed in
                let t = min(1, Float(Double(elapsed) / duration))
                let blend = CGFloat(min(1, max(0, (t - 0.12) / 0.40)))
                earbud.opacity = 1 - blend
                die.opacity = blend
                let growth = Float(blend)
                earbud.simdScale = SIMD3(repeating: 1 - growth * 0.57)
                die.simdScale = SIMD3(repeating: 0.5 + growth * 0.5)

                if reduced {
                    piece.model.simdOrientation = finish
                    return
                }

                let rise = abs(sin(t * .pi * 3.0)) * pow(1 - t, 1.6)
                node.simdPosition = piece.position + SIMD3(direction * sin(t * .pi * 2) * (1 - t) * 0.42, rise, rise * 0.42)
                piece.shadow.opacity = CGFloat(0.82 - rise * 0.5)
                piece.shadow.simdScale = SIMD3(repeating: 1 - rise * 0.25)

                let spin = min(t, spinTime) / spinTime
                let axis = simd_normalize(SIMD3<Float>(0.72, direction * 0.51, 0.41))
                let spinning = simd_quatf(angle: spin * (.pi * 4 + direction * .pi * 0.71), axis: axis) * initial
                let settle = max(0, (t - spinTime) / (1 - spinTime))
                piece.model.simdOrientation = simd_slerp(spinning, finish, 1 - pow(1 - settle, 3))
            },
            .run { _ in
                earbud.removeFromParentNode()
                die.opacity = 1
                die.simdScale = SIMD3(repeating: 1)
                piece.carrier.simdPosition = piece.position
                piece.model.simdOrientation = finish
            }
        ]))
    }

    private func idleAngles(_ index: Int) -> SCNVector3 {
        let sign: Float = index.isMultiple(of: 2) ? 1 : -1
        return SCNVector3(0.16, sign * 0.37, sign * 0.24)
    }

    private func makeEarbud() -> SCNNode {
        let shell = material(UIColor(white: 0.96, alpha: 1), roughness: 0.24)
        let tip = material(UIColor(white: 0.83, alpha: 1), roughness: 0.64)
        let mesh = material(UIColor(red: 0.04, green: 0.06, blue: 0.08, alpha: 1), roughness: 0.71)
        let chrome = material(UIColor(white: 0.62, alpha: 1), roughness: 0.25, metalness: 0.45)
        let root = SCNNode()

        func add(_ geometry: SCNGeometry, _ surface: SCNMaterial, at position: SIMD3<Float>,
                 scale: SIMD3<Float> = SIMD3(repeating: 1)) -> SCNNode {
            geometry.firstMaterial = surface
            let part = SCNNode(geometry: geometry)
            part.simdPosition = position
            part.simdScale = scale
            root.addChildNode(part)
            return part
        }

        let bulb = add(SCNSphere(radius: 0.46), shell, at: SIMD3(-0.10, 0.34, 0), scale: SIMD3(1.12, 0.88, 0.91))
        bulb.eulerAngles.z = -0.20
        let stem = add(SCNCapsule(capRadius: 0.145, height: 1.23), shell, at: SIMD3(0.21, -0.29, 0.11))
        stem.eulerAngles.z = 0.16
        let cushion = add(SCNSphere(radius: 0.28), tip, at: SIMD3(-0.44, 0.29, 0.01), scale: SIMD3(0.57, 0.91, 0.82))
        cushion.eulerAngles.z = -0.35
        let opening = add(SCNSphere(radius: 0.145), mesh, at: SIMD3(-0.57, 0.32, 0.02), scale: SIMD3(0.17, 1, 0.74))
        opening.eulerAngles.z = -0.35
        let grille = add(SCNCapsule(capRadius: 0.048, height: 0.26), mesh, at: SIMD3(-0.095, 0.46, 0.398), scale: SIMD3(1, 1, 0.34))
        grille.eulerAngles.z = 1.05
        _ = add(SCNSphere(radius: 0.048), mesh, at: SIMD3(0.25, 0.02, 0.25), scale: SIMD3(0.77, 1, 0.27))
        let cap = add(SCNCylinder(radius: 0.091, height: 0.029), chrome, at: SIMD3(0.307, -0.868, 0.11))
        cap.eulerAngles.z = 0.16
        return root
    }

    private func addLight(_ type: SCNLight.LightType, color: UIColor, intensity: CGFloat, at position: SIMD3<Float>) {
        let light = SCNLight()
        light.type = type
        light.color = color
        light.intensity = intensity
        let node = SCNNode()
        node.light = light
        node.simdPosition = position
        scene.rootNode.addChildNode(node)
    }
}
