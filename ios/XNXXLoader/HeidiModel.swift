import Combine
import Foundation
import SceneKit
import UIKit

enum HeidiModelError: LocalizedError {
    case missing
    case malformed(String)

    var errorDescription: String? {
        switch self {
        case .missing:
            return "Heidi.glb is not in the app bundle."
        case .malformed(let reason):
            return "Heidi.glb could not be read: \(reason)"
        }
    }
}

enum HeidiModelState: Equatable {
    case idle
    case loading
    case ready
    case failed(String)
}

/// Parses the bundled glTF binary into a SceneKit geometry. The web deck used
/// three.js for this; the native deck uses the same mesh and base-colour
/// texture, with no WebView in the path.
enum HeidiModelStoreState {
    static let modelDirectory = "assets/heidi"
    static let modelFile = "Heidi.glb"
}

final class HeidiModelStore: ObservableObject {
    @Published private(set) var state: HeidiModelState = .idle
    @Published private(set) var scene: SCNScene?

    private var started = false

    func loadIfNeeded() {
        guard !started, scene == nil else { return }
        #if DEBUG
        guard !UserDefaults.standard.bool(forKey: "selftest"),
              !UserDefaults.standard.bool(forKey: "skipModel")
        else {
            return
        }
        #endif
        started = true
        state = .loading

        DispatchQueue.global(qos: .userInitiated).async {
            do {
                let scene = try HeidiSceneBuilder.build()
                DispatchQueue.main.async {
                    self.scene = scene
                    self.state = .ready
                }
            } catch {
                DispatchQueue.main.async {
                    self.state = .failed(error.localizedDescription)
                }
            }
        }
    }
}

enum HeidiSceneBuilder {
    static let modelNodeName = "heidi"
    static let cameraNodeName = "heidi-camera"

    static func build() throws -> SCNScene {
        let asset = try HeidiGLB.load()
        let geometry = asset.geometry

        let scene = SCNScene()
        scene.background.contents = UIColor.clear

        let model = SCNNode(geometry: geometry)
        model.name = modelNodeName
        // The Tripo export faces +Z; a quarter turn gives the old left profile.
        model.eulerAngles = SCNVector3(0, -Float.pi / 2 + 0.08, 0)
        model.castsShadow = false
        scene.rootNode.addChildNode(model)

        addFloor(to: scene)
        addContactShadow(to: scene)
        addCamera(to: scene)
        addLights(to: scene)
        return scene
    }

    private static func addFloor(to scene: SCNScene) {
        let disc = SCNCylinder(radius: 0.50, height: 0.004)
        disc.radialSegmentCount = 90
        let discMaterial = SCNMaterial()
        discMaterial.lightingModel = .constant
        discMaterial.diffuse.contents = UIColor(red: 0.026, green: 0.026, blue: 0.034, alpha: 1)
        discMaterial.transparency = 0.86
        disc.materials = [discMaterial]
        let discNode = SCNNode(geometry: disc)
        discNode.position = SCNVector3(0, -0.009, 0)
        scene.rootNode.addChildNode(discNode)

        let ring = SCNTorus(ringRadius: 0.50, pipeRadius: 0.0018)
        ring.ringSegmentCount = 120
        ring.pipeSegmentCount = 8
        let ringMaterial = SCNMaterial()
        ringMaterial.lightingModel = .constant
        ringMaterial.diffuse.contents = UIColor(red: 1.0, green: 0.416, blue: 0.0, alpha: 1)
        ringMaterial.emission.contents = UIColor(red: 1.0, green: 0.416, blue: 0.0, alpha: 1)
        ring.materials = [ringMaterial]
        let ringNode = SCNNode(geometry: ring)
        ringNode.position = SCNVector3(0, -0.004, 0)
        scene.rootNode.addChildNode(ringNode)

        let halo = SCNTorus(ringRadius: 0.60, pipeRadius: 0.0009)
        halo.ringSegmentCount = 120
        halo.pipeSegmentCount = 6
        let haloMaterial = SCNMaterial()
        haloMaterial.lightingModel = .constant
        haloMaterial.diffuse.contents = UIColor(red: 1.0, green: 0.180, blue: 0.494, alpha: 1)
        haloMaterial.emission.contents = UIColor(red: 1.0, green: 0.180, blue: 0.494, alpha: 1)
        haloMaterial.transparency = 0.42
        halo.materials = [haloMaterial]
        let haloNode = SCNNode(geometry: halo)
        haloNode.position = SCNVector3(0, -0.004, 0)
        scene.rootNode.addChildNode(haloNode)
    }

    private static func addContactShadow(to scene: SCNScene) {
        let size = CGSize(width: 128, height: 128)
        let image = UIGraphicsImageRenderer(size: size).image { context in
            let colors = [
                UIColor.black.withAlphaComponent(0.55).cgColor,
                UIColor.clear.cgColor,
            ] as CFArray
            let locations: [CGFloat] = [0, 1]
            guard let gradient = CGGradient(
                colorsSpace: CGColorSpaceCreateDeviceRGB(),
                colors: colors,
                locations: locations
            ) else {
                return
            }
            let center = CGPoint(x: size.width / 2, y: size.height / 2)
            context.cgContext.drawRadialGradient(
                gradient,
                startCenter: center,
                startRadius: 1,
                endCenter: center,
                endRadius: size.width / 2,
                options: []
            )
        }

        let plane = SCNPlane(width: 0.46, height: 0.30)
        let material = SCNMaterial()
        material.lightingModel = .constant
        material.diffuse.contents = image
        material.transparency = 0.85
        material.isDoubleSided = true
        material.writesToDepthBuffer = false
        material.blendMode = .alpha
        plane.materials = [material]

        let node = SCNNode(geometry: plane)
        node.eulerAngles.x = -Float.pi / 2
        node.position = SCNVector3(0, -0.003, 0)
        scene.rootNode.addChildNode(node)
    }

    private static func addCamera(to scene: SCNScene) {
        let focus = SCNNode()
        focus.position = SCNVector3(0, 0.48, 0)
        scene.rootNode.addChildNode(focus)

        let camera = SCNCamera()
        camera.fieldOfView = 32
        camera.projectionDirection = .vertical
        camera.zNear = 0.01
        camera.zFar = 10
        camera.wantsHDR = true
        camera.wantsExposureAdaptation = false
        camera.exposureOffset = -0.08

        let cameraNode = SCNNode()
        cameraNode.name = cameraNodeName
        cameraNode.camera = camera
        cameraNode.position = SCNVector3(0, 0.60, 2.45)
        cameraNode.constraints = [SCNLookAtConstraint(target: focus)]
        scene.rootNode.addChildNode(cameraNode)
    }

    private static func addLights(to scene: SCNScene) {
        let ambient = SCNLight()
        ambient.type = .ambient
        ambient.color = UIColor(red: 0.36, green: 0.31, blue: 0.36, alpha: 1)
        ambient.intensity = 240
        let ambientNode = SCNNode()
        ambientNode.light = ambient
        scene.rootNode.addChildNode(ambientNode)

        let key = SCNLight()
        key.type = .directional
        key.color = UIColor(white: 1.0, alpha: 1)
        key.intensity = 400
        let keyNode = SCNNode()
        keyNode.light = key
        keyNode.position = SCNVector3(-2.0, 2.4, 2.6)
        scene.rootNode.addChildNode(keyNode)

        let pinkRim = SCNLight()
        pinkRim.type = .directional
        pinkRim.color = UIColor(red: 1.0, green: 0.180, blue: 0.494, alpha: 1)
        pinkRim.intensity = 260
        let pinkNode = SCNNode()
        pinkNode.light = pinkRim
        pinkNode.position = SCNVector3(-2.2, 1.0, -1.8)
        scene.rootNode.addChildNode(pinkNode)

        let orangeRim = SCNLight()
        orangeRim.type = .directional
        orangeRim.color = UIColor(red: 1.0, green: 0.416, blue: 0.0, alpha: 1)
        orangeRim.intensity = 320
        let orangeNode = SCNNode()
        orangeNode.light = orangeRim
        orangeNode.position = SCNVector3(2.1, 0.8, -1.5)
        scene.rootNode.addChildNode(orangeNode)

        let fill = SCNLight()
        fill.type = .omni
        fill.color = UIColor(red: 0.82, green: 0.76, blue: 0.86, alpha: 1)
        fill.intensity = 70
        fill.attenuationStartDistance = 0.5
        fill.attenuationEndDistance = 5
        let fillNode = SCNNode()
        fillNode.light = fill
        fillNode.position = SCNVector3(0.9, 0.7, 1.8)
        scene.rootNode.addChildNode(fillNode)
    }
}

// MARK: - GLB

private struct HeidiGLB {
    let geometry: SCNGeometry

    static func load(bundle: Bundle = .main) throws -> HeidiGLB {
        guard let root = bundle.resourceURL else {
            throw HeidiModelError.missing
        }
        let url = root.appendingPathComponent(
            "\(HeidiModelStoreState.modelDirectory)/\(HeidiModelStoreState.modelFile)"
        )
        guard FileManager.default.fileExists(atPath: url.path) else {
            throw HeidiModelError.missing
        }

        let file = try Data(contentsOf: url, options: .mappedIfSafe)
        guard file.count >= 20, uint32(file, 0) == 0x46546C67 else {
            throw HeidiModelError.malformed("not a GLB container")
        }
        guard uint32(file, 4) == 2 else {
            throw HeidiModelError.malformed("only glTF 2.0 is supported")
        }

        var cursor = 12
        var jsonChunk: Data?
        var binaryChunk: Data?
        while cursor + 8 <= file.count {
            let length = Int(uint32(file, cursor))
            let type = uint32(file, cursor + 4)
            cursor += 8
            guard length >= 0, cursor + length <= file.count else {
                throw HeidiModelError.malformed("truncated chunk")
            }
            let chunk = file.subdata(in: cursor..<(cursor + length))
            if type == 0x4E4F534A {
                jsonChunk = chunk
            } else if type == 0x004E4942 {
                binaryChunk = chunk
            }
            cursor += length
        }

        guard let jsonData = jsonChunk, let bin = binaryChunk else {
            throw HeidiModelError.malformed("missing JSON or binary chunk")
        }
        guard
            let json = try JSONSerialization.jsonObject(with: jsonData) as? [String: Any],
            let accessors = json["accessors"] as? [[String: Any]],
            let bufferViews = json["bufferViews"] as? [[String: Any]],
            let meshes = json["meshes"] as? [[String: Any]],
            meshes.count == 1,
            let firstMesh = meshes.first,
            let primitives = firstMesh["primitives"] as? [[String: Any]],
            primitives.count == 1,
            let primitive = primitives.first,
            let attributeMap = primitive["attributes"] as? [String: Any]
        else {
            throw HeidiModelError.malformed("expected one triangle primitive")
        }

        // The bundled Tripo export has one untransformed node. Fail closed on
        // anything richer instead of silently dropping node transforms.
        if let nodes = json["nodes"] as? [[String: Any]] {
            let transformed = nodes.contains { node in
                ["matrix", "translation", "rotation", "scale"].contains {
                    node[$0] != nil
                }
            }
            guard !transformed else {
                throw HeidiModelError.malformed("node transforms are not supported")
            }
        }

        func attribute(_ name: String) -> Int? {
            (attributeMap[name] as? NSNumber)?.intValue
        }

        guard let positionIndex = attribute("POSITION"),
              let normalIndex = attribute("NORMAL"),
              let uvIndex = attribute("TEXCOORD_0"),
              let indicesIndex = (primitive["indices"] as? NSNumber)?.intValue
        else {
            throw HeidiModelError.malformed("missing POSITION, NORMAL, TEXCOORD_0 or indices")
        }

        let positions = try accessorData(
            positionIndex,
            accessors: accessors,
            views: bufferViews,
            bin: bin
        )
        let normals = try accessorData(
            normalIndex,
            accessors: accessors,
            views: bufferViews,
            bin: bin
        )
        let uvs = try accessorData(
            uvIndex,
            accessors: accessors,
            views: bufferViews,
            bin: bin
        )
        let indices = try accessorData(
            indicesIndex,
            accessors: accessors,
            views: bufferViews,
            bin: bin
        )

        guard positions.count == normals.count,
              positions.count == uvs.count,
              positions.components == 3,
              normals.components == 3,
              uvs.components == 2,
              positions.componentSize == 4,
              normals.componentSize == 4,
              uvs.componentSize == 4,
              indices.components == 1,
              indices.count % 3 == 0
        else {
            throw HeidiModelError.malformed("unexpected attribute layout")
        }

        let positionSource = SCNGeometrySource(
            data: positions.data,
            semantic: .vertex,
            vectorCount: positions.count,
            usesFloatComponents: true,
            componentsPerVector: 3,
            bytesPerComponent: 4,
            dataOffset: 0,
            dataStride: positions.stride
        )
        let normalSource = SCNGeometrySource(
            data: normals.data,
            semantic: .normal,
            vectorCount: normals.count,
            usesFloatComponents: true,
            componentsPerVector: 3,
            bytesPerComponent: 4,
            dataOffset: 0,
            dataStride: normals.stride
        )
        let uvSource = SCNGeometrySource(
            data: uvs.data,
            semantic: .texcoord,
            vectorCount: uvs.count,
            usesFloatComponents: true,
            componentsPerVector: 2,
            bytesPerComponent: 4,
            dataOffset: 0,
            dataStride: uvs.stride
        )
        let element = SCNGeometryElement(
            data: indices.data,
            primitiveType: .triangles,
            primitiveCount: indices.count / 3,
            bytesPerIndex: indices.componentSize
        )
        let geometry = SCNGeometry(
            sources: [positionSource, normalSource, uvSource],
            elements: [element]
        )

        let material = SCNMaterial()
        material.name = "heidi-base"
        material.lightingModel = .blinn
        material.isDoubleSided = true
        material.diffuse.wrapS = .clamp
        material.diffuse.wrapT = .clamp
        material.diffuse.mipFilter = .linear
        material.diffuse.magnificationFilter = .linear
        material.diffuse.maxAnisotropy = 8
        material.diffuse.intensity = 0.7
        material.ambient.contents = UIColor(white: 0.06, alpha: 1)
        material.specular.contents = UIColor(white: 0.08, alpha: 1)
        material.shininess = 0.12
        if let texture = imageData(json: json, views: bufferViews, bin: bin) {
            material.diffuse.contents = texture
        } else {
            material.diffuse.contents = UIColor(red: 0.72, green: 0.58, blue: 0.50, alpha: 1)
        }
        geometry.materials = [material]

        return HeidiGLB(geometry: geometry)
    }

    private static func imageData(
        json: [String: Any],
        views: [[String: Any]],
        bin: Data
    ) -> UIImage? {
        guard
            let images = json["images"] as? [[String: Any]],
            let image = images.first,
            let viewIndex = (image["bufferView"] as? NSNumber)?.intValue,
            viewIndex >= 0,
            viewIndex < views.count
        else {
            return nil
        }
        let view = views[viewIndex]
        let offset = (view["byteOffset"] as? NSNumber)?.intValue ?? 0
        let length = (view["byteLength"] as? NSNumber)?.intValue ?? 0
        guard length > 0, offset >= 0, offset + length <= bin.count else {
            return nil
        }
        return UIImage(data: bin.subdata(in: offset..<(offset + length)))
    }

    private struct AccessorData {
        let data: Data
        let count: Int
        let components: Int
        let componentSize: Int
        let stride: Int
    }

    private static func accessorData(
        _ index: Int,
        accessors: [[String: Any]],
        views: [[String: Any]],
        bin: Data
    ) throws -> AccessorData {
        guard index >= 0, index < accessors.count else {
            throw HeidiModelError.malformed("accessor index out of range")
        }
        let accessor = accessors[index]
        guard
            let count = (accessor["count"] as? NSNumber)?.intValue,
            let type = accessor["type"] as? String,
            let componentType = (accessor["componentType"] as? NSNumber)?.intValue,
            let viewIndex = (accessor["bufferView"] as? NSNumber)?.intValue,
            viewIndex >= 0,
            viewIndex < views.count
        else {
            throw HeidiModelError.malformed("incomplete accessor")
        }

        let components: Int
        switch type {
        case "SCALAR": components = 1
        case "VEC2": components = 2
        case "VEC3": components = 3
        case "VEC4": components = 4
        default:
            throw HeidiModelError.malformed("unsupported accessor type \(type)")
        }

        let componentSize: Int
        switch componentType {
        case 5126, 5125, 5124: componentSize = 4
        case 5123, 5122: componentSize = 2
        case 5121, 5120: componentSize = 1
        default:
            throw HeidiModelError.malformed("unsupported component type \(componentType)")
        }

        let accessorOffset = (accessor["byteOffset"] as? NSNumber)?.intValue ?? 0
        let view = views[viewIndex]
        let viewOffset = (view["byteOffset"] as? NSNumber)?.intValue ?? 0
        let stride = (view["byteStride"] as? NSNumber)?.intValue
            ?? (components * componentSize)
        let start = viewOffset + accessorOffset
        let needed = (count - 1) * stride + components * componentSize
        guard count > 0, start >= 0, needed > 0, start + needed <= bin.count else {
            throw HeidiModelError.malformed("accessor points outside the binary chunk")
        }

        return AccessorData(
            data: bin.subdata(in: start..<(start + needed)),
            count: count,
            components: components,
            componentSize: componentSize,
            stride: stride
        )
    }

    private static func uint32(_ data: Data, _ offset: Int) -> UInt32 {
        data.withUnsafeBytes {
            $0.loadUnaligned(fromByteOffset: offset, as: UInt32.self)
        }.littleEndian
    }
}
