import SceneKit
import SwiftUI
import UIKit

struct HeidiModelView: View {
    @ObservedObject var store: HeidiModelStore

    var body: some View {
        ZStack {
            SceneKitStage(scene: store.scene)
                .opacity(store.scene == nil ? 0 : 1)

            if store.scene == nil {
                loadingState
                    .allowsHitTesting(false)
            }
        }
        .onAppear { store.loadIfNeeded() }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Rotating 3D Heidi model")
    }

    @ViewBuilder
    private var loadingState: some View {
        switch store.state {
        case .failed(let reason):
            VStack(spacing: 7) {
                Image(systemName: "cube.transparent")
                    .font(.system(size: 25, weight: .light))
                Text("3D UNAVAILABLE")
                    .font(.system(size: 9, weight: .heavy))
                    .tracking(1.8)
                Text(reason)
                    .font(.system(size: 8.5, weight: .medium))
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
                    .padding(.horizontal, 24)
            }
            .foregroundStyle(DeckTheme.red.opacity(0.9))
        case .idle, .loading, .ready:
            VStack(spacing: 8) {
                Image(systemName: "cube.transparent")
                    .font(.system(size: 22, weight: .light))
                    .foregroundStyle(DeckTheme.orange.opacity(0.75))
                Text("BUILDING 3D")
                    .font(.system(size: 8.5, weight: .heavy))
                    .tracking(1.8)
                    .foregroundStyle(DeckTheme.dim)
            }
        }
    }
}

private struct SceneKitStage: UIViewRepresentable {
    let scene: SCNScene?

    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    func makeUIView(context: Context) -> SCNView {
        let view = SCNView(frame: .zero)
        view.backgroundColor = .clear
        view.isOpaque = false
        view.antialiasingMode = .multisampling4X
        view.preferredFramesPerSecond = 30
        view.autoenablesDefaultLighting = false
        view.allowsCameraControl = false
        view.isPlaying = true
        view.rendersContinuously = false
        view.isAccessibilityElement = true
        view.accessibilityLabel = "3D Heidi model"

        let pan = UIPanGestureRecognizer(
            target: context.coordinator,
            action: #selector(Coordinator.handlePan(_:))
        )
        pan.delegate = context.coordinator
        view.addGestureRecognizer(pan)
        context.coordinator.attach(scene: scene, to: view)
        return view
    }

    func updateUIView(_ view: SCNView, context: Context) {
        context.coordinator.attach(scene: scene, to: view)
    }

    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        private weak var view: SCNView?
        private weak var model: SCNNode?
        private var resumeWork: DispatchWorkItem?

        func attach(scene: SCNScene?, to view: SCNView) {
            self.view = view
            guard let scene else {
                view.scene = nil
                model = nil
                return
            }
            if let current = view.scene, current === scene { return }

            view.scene = scene
            view.pointOfView = scene.rootNode.childNode(
                withName: HeidiSceneBuilder.cameraNodeName,
                recursively: true
            )
            model = scene.rootNode.childNode(
                withName: HeidiSceneBuilder.modelNodeName,
                recursively: true
            )
            startSway()
        }

        @objc func handlePan(_ gesture: UIPanGestureRecognizer) {
            guard let view, let model else { return }

            switch gesture.state {
            case .began:
                resumeWork?.cancel()
                model.removeAction(forKey: "sway")
            case .changed:
                let translation = gesture.translation(in: view)
                model.eulerAngles.y += Float(translation.x) * 0.010
                gesture.setTranslation(.zero, in: view)
            case .ended, .cancelled, .failed:
                scheduleSway()
            default:
                break
            }
        }

        func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
            guard
                let pan = gestureRecognizer as? UIPanGestureRecognizer,
                let target = pan.view
            else {
                return true
            }
            let velocity = pan.velocity(in: target)
            return abs(velocity.x) > abs(velocity.y)
        }

        private func scheduleSway() {
            resumeWork?.cancel()
            let work = DispatchWorkItem { [weak self] in self?.startSway() }
            resumeWork = work
            DispatchQueue.main.asyncAfter(deadline: .now() + 4, execute: work)
        }

        private func startSway() {
            guard let model else { return }
            model.removeAction(forKey: "sway")

            let right = SCNAction.rotateBy(x: 0, y: 0.30, z: 0, duration: 6)
            right.timingMode = .easeInEaseOut
            let left = SCNAction.rotateBy(x: 0, y: -0.60, z: 0, duration: 12)
            left.timingMode = .easeInEaseOut
            let back = SCNAction.rotateBy(x: 0, y: 0.30, z: 0, duration: 6)
            back.timingMode = .easeInEaseOut
            let sequence = SCNAction.sequence([right, left, back])
            model.runAction(.repeatForever(sequence), forKey: "sway")
        }
    }
}
