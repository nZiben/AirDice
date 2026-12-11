import SceneKit
import simd
import UIKit

struct DiceGeometry {
    private struct Face {
        let indices: [Int]
        let center: SIMD3<Float>
        let normal: SIMD3<Float>

        var orientation: simd_quatf {
            let up: SIMD3<Float> = abs(normal.y) > 0.96 ? SIMD3(0, 0, -1) : SIMD3(0, 1, 0)
            let right = simd_normalize(simd_cross(up, normal))
            return simd_quatf(simd_float3x3(columns: (right, simd_cross(normal, right), normal)))
        }
    }

    let node: SCNNode
    let resultOrientation: simd_quatf

    init(die: Die, result: Int?, decision: Bool) {
        let ivory = material(UIColor(red: 0.91, green: 0.94, blue: 0.98, alpha: 1), roughness: 0.32)
        let ink = material(UIColor(red: 0.04, green: 0.09, blue: 0.15, alpha: 1), roughness: 0.64)

        if die == .d100 || decision {
            let coin = SCNCylinder(radius: 0.74, height: 0.42)
            coin.radialSegmentCount = 36
            coin.firstMaterial = ivory
            let body = SCNNode(geometry: coin)
            body.eulerAngles.x = .pi / 2
            node = SCNNode()
            node.addChildNode(body)
            let front = SCNNode()
            front.position.z = 0.216
            node.addChildNode(front)
            let ring = SCNTorus(ringRadius: 0.58, pipeRadius: 0.015)
            ring.firstMaterial = ink
            let ringNode = SCNNode(geometry: ring)
            ringNode.eulerAngles.x = .pi / 2
            front.addChildNode(ringNode)
            label(decision ? "?" : result.map(String.init) ?? "%", width: 0.8, onto: front, ink: ink)
            resultOrientation = simd_quatf(angle: 0, axis: SIMD3(0, 0, 1))
            return
        }

        if die == .d6 {
            let box = SCNBox(width: 1.26, height: 1.26, length: 1.26, chamferRadius: 0.145)
            box.firstMaterial = ivory
            node = SCNNode(geometry: box)
            let outward: [SIMD3<Float>] = [
                SIMD3(0, 0, 1), SIMD3(1, 0, 0), SIMD3(0, 1, 0),
                SIMD3(0, -1, 0), SIMD3(-1, 0, 0), SIMD3(0, 0, -1)
            ]
            let inset: Float = 0.295
            let layouts: [[SIMD2<Float>]] = [
                [.zero],
                [SIMD2(-1, 1), SIMD2(1, -1)],
                [SIMD2(-1, 1), .zero, SIMD2(1, -1)],
                [SIMD2(-1, 1), SIMD2(1, 1), SIMD2(-1, -1), SIMD2(1, -1)],
                [SIMD2(-1, 1), SIMD2(1, 1), .zero, SIMD2(-1, -1), SIMD2(1, -1)],
                [SIMD2(-1, 1), SIMD2(1, 1), SIMD2(-1, 0), SIMD2(1, 0), SIMD2(-1, -1), SIMD2(1, -1)]
            ]
            let pip = SCNSphere(radius: 0.088)
            pip.segmentCount = 12
            pip.firstMaterial = ink
            for (index, normal) in outward.enumerated() {
                let face = Face(indices: [], center: normal * 0.629, normal: normal)
                let carrier = SCNNode()
                carrier.simdPosition = face.center
                carrier.simdOrientation = face.orientation
                node.addChildNode(carrier)
                for xy in layouts[index] {
                    let mark = SCNNode(geometry: pip)
                    mark.simdPosition = SIMD3(xy.x * inset, xy.y * inset, 0)
                    mark.scale.z = 0.14
                    carrier.addChildNode(mark)
                }
            }
            let shown = outward[(result ?? 1) - 1]
            resultOrientation = Face(indices: [], center: .zero, normal: shown).orientation.inverse
            return
        }

        let points = Self.points(for: die)
        let faces = Self.faces(of: points)
        var triangles: [SCNVector3] = []
        var normals: [SCNVector3] = []
        for face in faces {
            for index in 1..<(face.indices.count - 1) {
                let indices = [face.indices[0], face.indices[index], face.indices[index + 1]]
                triangles.append(contentsOf: indices.map { SCNVector3(points[$0]) })
                normals.append(contentsOf: indices.map { _ in SCNVector3(face.normal) })
            }
        }
        let geometry = SCNGeometry(
            sources: [SCNGeometrySource(vertices: triangles), SCNGeometrySource(normals: normals)],
            elements: [SCNGeometryElement(indices: triangles.indices.map(Int32.init), primitiveType: .triangles)]
        )
        geometry.firstMaterial = ivory
        node = SCNNode(geometry: geometry)
        for (index, face) in faces.enumerated() {
            let carrier = SCNNode()
            carrier.simdPosition = face.center + face.normal * 0.007
            carrier.simdOrientation = face.orientation
            node.addChildNode(carrier)
            let width: CGFloat = faces.count >= 12 ? 0.30 : 0.37
            label(String(index + 1), width: width, onto: carrier, ink: ink)
        }
        resultOrientation = faces[(result ?? 1) - 1].orientation.inverse
    }

    // Convex hull planes merge coplanar triangles into individual numbered faces.
    private static func faces(of points: [SIMD3<Float>]) -> [Face] {
        var found: Set<[Int]> = []
        var faces: [Face] = []
        for i in points.indices {
            for j in (i + 1)..<points.count {
                for k in (j + 1)..<points.count {
                    let cross = simd_cross(points[j] - points[i], points[k] - points[i])
                    guard simd_length_squared(cross) > 0.000001 else { continue }
                    var normal = simd_normalize(cross)
                    if simd_dot(normal, points[i]) < 0 { normal = -normal }
                    let distances = points.map { simd_dot(normal, $0 - points[i]) }
                    guard distances.allSatisfy({ $0 < 0.001 }) else { continue }
                    let indices = distances.indices.filter { abs(distances[$0]) < 0.001 }
                    guard found.insert(indices).inserted else { continue }
                    let center = indices.map { points[$0] }.reduce(SIMD3<Float>.zero, +) / Float(indices.count)
                    let right = simd_normalize(points[i] - center)
                    let up = simd_cross(normal, right)
                    let ordered = indices.sorted {
                        let lhs = points[$0] - center
                        let rhs = points[$1] - center
                        return atan2(simd_dot(lhs, up), simd_dot(lhs, right)) < atan2(simd_dot(rhs, up), simd_dot(rhs, right))
                    }
                    faces.append(Face(indices: ordered, center: center, normal: normal))
                }
            }
        }
        return faces
    }

    private static func points(for die: Die) -> [SIMD3<Float>] {
        let phi: Float = (1 + sqrt(5)) / 2
        let signs: [Float] = [-1, 1]
        var vertices: [SIMD3<Float>] = []
        switch die {
        case .d4:
            vertices = [SIMD3(1, 1, 1), SIMD3(-1, -1, 1), SIMD3(-1, 1, -1), SIMD3(1, -1, -1)]
        case .d8:
            vertices = signs.flatMap { [SIMD3($0, 0, 0), SIMD3(0, $0, 0), SIMD3(0, 0, $0)] }
        case .d10:
            let shallow: Float = (1 - cos(.pi / 5)) / (1 + cos(.pi / 5))
            vertices = [SIMD3(0, 0, 1), SIMD3(0, 0, -1)]
            for i in 0..<10 {
                let angle = Float(i) * .pi / 5
                vertices.append(SIMD3(cos(angle), sin(angle), i.isMultiple(of: 2) ? shallow : -shallow))
            }
        case .d12:
            for x in signs {
                for y in signs {
                    vertices += [
                        SIMD3(0, x / phi, y * phi), SIMD3(y * phi, 0, x / phi), SIMD3(x / phi, y * phi, 0),
                        SIMD3(x, y, 1), SIMD3(x, y, -1)
                    ]
                }
            }
        case .d20:
            for x in signs {
                for y in signs {
                    vertices += [SIMD3(0, x, y * phi), SIMD3(y * phi, 0, x), SIMD3(x, y * phi, 0)]
                }
            }
        case .d6, .d100:
            return []
        }
        let radius = vertices.map { simd_length($0) }.max() ?? 1
        return vertices.map { $0 * (0.96 / radius) }
    }
}

private func label(_ text: String, width: CGFloat, onto node: SCNNode, ink: SCNMaterial) {
    let geometry = SCNText(string: text, extrusionDepth: 0.035)
    geometry.font = .monospacedDigitSystemFont(ofSize: 1, weight: .heavy)
    geometry.flatness = 0.015
    geometry.firstMaterial = ink
    let mark = SCNNode(geometry: geometry)
    let (low, high) = geometry.boundingBox
    let factor = Float(width) / max(high.x - low.x, high.y - low.y, 0.01)
    mark.pivot = SCNMatrix4MakeTranslation((low.x + high.x) / 2, (low.y + high.y) / 2, 0)
    mark.scale = SCNVector3(factor, factor, factor)
    node.addChildNode(mark)
}

func material(_ color: UIColor, roughness: CGFloat, metalness: CGFloat = 0) -> SCNMaterial {
    let surface = SCNMaterial()
    surface.lightingModel = .physicallyBased
    surface.diffuse.contents = color
    surface.roughness.contents = roughness
    surface.metalness.contents = metalness
    return surface
}
