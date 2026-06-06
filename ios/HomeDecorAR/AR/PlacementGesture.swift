import RealityKit
import ARKit

// RealityKit ships with built-in entity gestures — translation, rotation, scale —
// installed via `arView.installGestures([.translation, .rotation, .scale], for:)`.
// They handle plane-constrained drag, two-finger rotation, and pinch scale out of the box.
//
// This file exists as a hook for future custom gestures (e.g. snap-to-wall,
// long-press to delete, two-finger raise/lower for shelf-height placement).
// Add new UIGestureRecognizer subclasses here and wire them in `ARSceneView.makeUIView`.

extension ARView {
    /// Convenience wrapper to keep call sites clean.
    func installStandardGestures(for entity: HasCollision) {
        installGestures([.translation, .rotation, .scale], for: entity)
    }
}
