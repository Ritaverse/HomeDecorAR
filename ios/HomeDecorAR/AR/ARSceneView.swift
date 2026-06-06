import SwiftUI
import RealityKit
import ARKit

struct ARSceneView: UIViewRepresentable {
    @EnvironmentObject var vm: ARSceneViewModel

    func makeUIView(context: Context) -> ARView {
        let arView = ARView(frame: .zero, cameraMode: .ar, automaticallyConfigureSession: false)

        let config = ARWorldTrackingConfiguration()
        config.planeDetection = [.horizontal, .vertical]
        config.environmentTexturing = .automatic
        if ARWorldTrackingConfiguration.supportsFrameSemantics(.personSegmentationWithDepth) {
            config.frameSemantics.insert(.personSegmentationWithDepth)
        }
        if ARWorldTrackingConfiguration.supportsSceneReconstruction(.mesh) {
            config.sceneReconstruction = .mesh
        }
        arView.session.run(config, options: [.resetTracking, .removeExistingAnchors])
        arView.environment.sceneUnderstanding.options.insert(.occlusion)

        let tap = UITapGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.handleTap(_:)))
        arView.addGestureRecognizer(tap)
        context.coordinator.arView = arView

        vm.attach(arView: arView)
        return arView
    }

    func updateUIView(_ uiView: ARView, context: Context) {}

    func makeCoordinator() -> Coordinator { Coordinator(vm: vm) }

    @MainActor
    final class Coordinator: NSObject {
        weak var arView: ARView?
        let vm: ARSceneViewModel
        init(vm: ARSceneViewModel) { self.vm = vm }

        /// Tap on an empty area places a procedural cube — useful for verifying the
        /// AR pipeline before any backend is wired. Tapping on an existing entity
        /// is left for RealityKit's installed gestures (drag/rotate/scale).
        @objc func handleTap(_ recognizer: UITapGestureRecognizer) {
            guard let arView else { return }
            let point = recognizer.location(in: arView)

            // If the tap hit an existing entity, let the entity gestures handle it.
            if arView.entity(at: point) != nil { return }

            // Raycast to a plane; fall back to estimated plane.
            let query = arView.makeRaycastQuery(from: point,
                                                allowing: .estimatedPlane,
                                                alignment: .any)
            guard let q = query, let result = arView.session.raycast(q).first else { return }
            vm.placeDemoCube(at: result.worldTransform)
        }
    }
}
