import SwiftUI

@main
struct HomeDecorARApp: App {
    @StateObject private var sceneVM = ARSceneViewModel()
    @StateObject private var coordinator = PromptCoordinator()
    private let coreData = CoreDataStack.shared

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(sceneVM)
                .environmentObject(coordinator)
                .environment(\.managedObjectContext, coreData.container.viewContext)
        }
    }
}

struct RootView: View {
    @EnvironmentObject var sceneVM: ARSceneViewModel
    @EnvironmentObject var coordinator: PromptCoordinator
    @State private var showingScenes = false

    var body: some View {
        ZStack(alignment: .bottom) {
            ARSceneView()
                .ignoresSafeArea()

            VStack(spacing: 12) {
                if let status = coordinator.statusLine {
                    StatusPill(text: status)
                }
                PromptInputView()
            }
            .padding(.horizontal)
            .padding(.bottom, 24)
        }
        .overlay(alignment: .topTrailing) {
            VStack(spacing: 10) {
                Button {
                    showingScenes = true
                } label: {
                    Image(systemName: "square.stack.3d.up")
                        .font(.title2)
                        .padding(10)
                        .background(.ultraThinMaterial, in: Circle())
                }
                Button {
                    sceneVM.clear()
                } label: {
                    Image(systemName: "trash")
                        .font(.title3)
                        .padding(10)
                        .background(.ultraThinMaterial, in: Circle())
                }
                .disabled(sceneVM.placedItems.isEmpty)
                .opacity(sceneVM.placedItems.isEmpty ? 0.4 : 1)
            }
            .padding()
        }
        .errorToast(Binding(
            get: { sceneVM.lastError ?? coordinator.lastError },
            set: { newValue in
                if newValue == nil {
                    sceneVM.lastError = nil
                    coordinator.lastError = nil
                }
            }
        ))
        .sheet(isPresented: $showingScenes) {
            SavedScenesView()
        }
        .sheet(item: $coordinator.askUser) { ask in
            AskUserSheet(ask: ask)
        }
        .sheet(item: $coordinator.candidates) { list in
            ModelPickerSheet(list: list)
        }
        .sheet(item: $coordinator.generation) { job in
            GenerationProgressView(job: job)
        }
        .onChange(of: coordinator.finalizedURL) { _, url in
            guard let url else { return }
            Task { await sceneVM.placeModel(from: url, scaleMeters: coordinator.finalizedScale) }
        }
    }
}

struct StatusPill: View {
    let text: String
    var body: some View {
        Text(text)
            .font(.footnote.weight(.medium))
            .padding(.horizontal, 12).padding(.vertical, 6)
            .background(.ultraThinMaterial, in: Capsule())
    }
}
