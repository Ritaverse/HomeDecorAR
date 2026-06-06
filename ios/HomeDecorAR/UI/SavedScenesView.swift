import SwiftUI
import CoreData

struct SavedScenesView: View {
    @EnvironmentObject var sceneVM: ARSceneViewModel
    @Environment(\.managedObjectContext) private var ctx
    @Environment(\.dismiss) private var dismiss

    @FetchRequest(sortDescriptors: [NSSortDescriptor(keyPath: \SavedScene.createdAt, ascending: false)])
    private var scenes: FetchedResults<SavedScene>

    var body: some View {
        NavigationStack {
            List {
                if scenes.isEmpty {
                    ContentUnavailableView("No saved scenes",
                                           systemImage: "square.stack.3d.up.slash",
                                           description: Text("Tap save while decorating to keep a room."))
                }
                ForEach(scenes) { scene in
                    Button { load(scene) } label: { row(scene) }
                        .buttonStyle(.plain)
                }
                .onDelete { idx in
                    for scene in idx.map({ scenes[$0] }) {
                        if let id = scene.id { WorldMapStore.delete(id: id) }
                        ctx.delete(scene)
                    }
                    try? ctx.save()
                }
            }
            .navigationTitle("Scenes")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Save current") { Task { await save() } }
                }
                ToolbarItem(placement: .topBarLeading) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }

    private func row(_ scene: SavedScene) -> some View {
        HStack {
            if let data = scene.thumbnail, let img = UIImage(data: data) {
                Image(uiImage: img).resizable().scaledToFill()
                    .frame(width: 60, height: 60).clipShape(RoundedRectangle(cornerRadius: 8))
            } else {
                RoundedRectangle(cornerRadius: 8)
                    .fill(Color(.tertiarySystemFill))
                    .frame(width: 60, height: 60)
                    .overlay(Image(systemName: "cube.transparent").foregroundStyle(.secondary))
            }
            VStack(alignment: .leading) {
                Text(scene.name ?? "Untitled").font(.headline)
                Text(scene.createdAt ?? .now, style: .date).font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            Image(systemName: "chevron.right").foregroundStyle(.tertiary)
        }
    }

    private func save() async {
        guard let map = await sceneVM.currentWorldMap() else {
            sceneVM.lastError = "Move the camera around a bit more — world tracking isn't ready."
            return
        }
        let id = UUID()
        do {
            _ = try WorldMapStore.save(map, items: sceneVM.itemRecords(), id: id)
            let entity = SavedScene(context: ctx)
            entity.id = id
            entity.name = "Room \(scenes.count + 1)"
            entity.createdAt = .now
            entity.worldMapPath = (try WorldMapStore.mapURL(id: id)).path
            if let img = await sceneVM.snapshot() {
                entity.thumbnail = img.jpegData(compressionQuality: 0.7)
            }
            try ctx.save()
            dismiss()
        } catch {
            sceneVM.lastError = "Save failed: \(error.localizedDescription)"
        }
    }

    private func load(_ scene: SavedScene) {
        guard let id = scene.id else { return }
        Task {
            do {
                let map = try WorldMapStore.loadMap(id: id)
                let items = try WorldMapStore.loadItems(id: id)
                await sceneVM.loadScene(worldMap: map, items: items)
                dismiss()
            } catch {
                sceneVM.lastError = "Load failed: \(error.localizedDescription)"
            }
        }
    }
}
