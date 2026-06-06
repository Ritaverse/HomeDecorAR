import Foundation
import RealityKit
import ARKit
import Combine
import UIKit
import simd

@MainActor
final class ARSceneViewModel: ObservableObject {
    @Published private(set) var placedItems: [PlacedItem] = []
    @Published var lastError: String?

    private weak var arView: ARView?

    func attach(arView: ARView) {
        self.arView = arView
    }

    /// Loads a USDZ from `url`, anchors it ~1m in front of the camera on a plane if available,
    /// applies the suggested real-world scale, and installs translation/rotation/scale gestures.
    @discardableResult
    func placeModel(from url: URL,
                    scaleMeters: Float?,
                    initialTransform: simd_float4x4? = nil) async -> PlacedItem? {
        guard let arView else { return nil }
        do {
            let entity = try ModelEntity.loadModel(contentsOf: url)
            if let scaleMeters {
                let bounds = entity.visualBounds(relativeTo: nil)
                let currentHeight = max(bounds.extents.y, 0.0001)
                let factor = scaleMeters / currentHeight
                entity.scale = SIMD3<Float>(repeating: factor)
            }
            entity.generateCollisionShapes(recursive: true)

            let anchor: AnchorEntity
            if let initialTransform {
                anchor = AnchorEntity(world: initialTransform)
            } else {
                anchor = AnchorEntity(.plane(.horizontal,
                                             classification: .any,
                                             minimumBounds: SIMD2<Float>(0.1, 0.1)))
            }
            anchor.addChild(entity)
            arView.scene.addAnchor(anchor)

            arView.installGestures([.translation, .rotation, .scale], for: entity)

            let item = PlacedItem(id: UUID(),
                                  name: url.deletingPathExtension().lastPathComponent,
                                  modelURL: url,
                                  scaleMeters: scaleMeters,
                                  anchor: anchor,
                                  entity: entity)
            placedItems.append(item)
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            return item
        } catch {
            lastError = "Couldn't load model: \(error.localizedDescription)"
            return nil
        }
    }

    /// Drops a procedurally-generated cube at `worldTransform`. Used as a tap-to-place
    /// demo before any USDZ has come back from the backend — verifies that gestures,
    /// occlusion, and anchoring work even when offline.
    func placeDemoCube(at worldTransform: simd_float4x4) {
        guard let arView else { return }
        let mesh = MeshResource.generateBox(size: 0.12, cornerRadius: 0.012)
        let material = SimpleMaterial(color: .systemTeal, roughness: 0.4, isMetallic: false)
        let entity = ModelEntity(mesh: mesh, materials: [material])
        entity.generateCollisionShapes(recursive: true)

        let anchor = AnchorEntity(world: worldTransform)
        anchor.addChild(entity)
        arView.scene.addAnchor(anchor)
        arView.installGestures([.translation, .rotation, .scale], for: entity)

        let item = PlacedItem(id: UUID(),
                              name: "Demo cube",
                              modelURL: URL(fileURLWithPath: "/demo-cube"),
                              scaleMeters: 0.12,
                              anchor: anchor,
                              entity: entity,
                              isDemo: true)
        placedItems.append(item)
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
    }

    func remove(_ item: PlacedItem) {
        arView?.scene.removeAnchor(item.anchor)
        placedItems.removeAll { $0.id == item.id }
    }

    func clear() {
        for item in placedItems { arView?.scene.removeAnchor(item.anchor) }
        placedItems.removeAll()
    }

    func snapshot() async -> UIImage? {
        guard let arView else { return nil }
        return await withCheckedContinuation { cont in
            arView.snapshot(saveToHDR: false) { image in cont.resume(returning: image) }
        }
    }

    func currentWorldMap() async -> ARWorldMap? {
        guard let session = arView?.session else { return nil }
        return try? await session.currentWorldMap()
    }

    /// Snapshot of all placed items as serializable records.
    /// Demo cubes are skipped — they have no remote URL to re-download on load.
    func itemRecords() -> [PlacedItemRecord] {
        placedItems.compactMap { item in
            guard !item.isDemo else { return nil }
            let world = item.anchor.transformMatrix(relativeTo: nil)
            return PlacedItemRecord(
                id: item.id,
                name: item.name,
                modelURL: item.modelURL,
                scaleMeters: item.scaleMeters,
                transform: TransformMatrix(world)
            )
        }
    }

    /// Re-runs the session against a saved world map and re-instantiates items.
    func loadScene(worldMap: ARWorldMap, items: [PlacedItemRecord]) async {
        guard let arView else { return }
        clear()

        let config = ARWorldTrackingConfiguration()
        config.planeDetection = [.horizontal, .vertical]
        config.environmentTexturing = .automatic
        config.initialWorldMap = worldMap
        if ARWorldTrackingConfiguration.supportsFrameSemantics(.personSegmentationWithDepth) {
            config.frameSemantics.insert(.personSegmentationWithDepth)
        }
        if ARWorldTrackingConfiguration.supportsSceneReconstruction(.mesh) {
            config.sceneReconstruction = .mesh
        }
        arView.session.run(config, options: [.resetTracking, .removeExistingAnchors])

        for record in items {
            await placeModel(from: record.modelURL,
                             scaleMeters: record.scaleMeters,
                             initialTransform: record.transform.matrix)
        }
    }
}

struct PlacedItem: Identifiable {
    let id: UUID
    let name: String
    let modelURL: URL
    let scaleMeters: Float?
    let anchor: AnchorEntity
    let entity: ModelEntity
    var isDemo: Bool = false
}

/// Codable record of a placed item, suitable for sidecar JSON persistence.
struct PlacedItemRecord: Codable, Identifiable {
    let id: UUID
    let name: String
    let modelURL: URL
    let scaleMeters: Float?
    let transform: TransformMatrix
}

/// Codable wrapper around simd_float4x4 (column-major, 16 floats).
struct TransformMatrix: Codable {
    let columns: [SIMD4<Float>]
    init(_ m: simd_float4x4) {
        self.columns = [m.columns.0, m.columns.1, m.columns.2, m.columns.3]
    }
    var matrix: simd_float4x4 {
        simd_float4x4(columns: (columns[0], columns[1], columns[2], columns[3]))
    }
}

private extension ARSession {
    func currentWorldMap() async throws -> ARWorldMap {
        try await withCheckedThrowingContinuation { cont in
            getCurrentWorldMap { map, error in
                if let map { cont.resume(returning: map) }
                else { cont.resume(throwing: error ?? NSError(domain: "AR", code: -1)) }
            }
        }
    }
}
