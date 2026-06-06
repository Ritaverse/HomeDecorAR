import Foundation
import ARKit

enum WorldMapStore {
    static func directory() throws -> URL {
        let base = try FileManager.default.url(for: .applicationSupportDirectory,
                                               in: .userDomainMask, appropriateFor: nil, create: true)
        let dir = base.appendingPathComponent("WorldMaps", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    static func mapURL(id: UUID) throws -> URL {
        try directory().appendingPathComponent("\(id.uuidString).arworldmap")
    }

    static func itemsURL(id: UUID) throws -> URL {
        try directory().appendingPathComponent("\(id.uuidString).items.json")
    }

    static func save(_ map: ARWorldMap, items: [PlacedItemRecord], id: UUID) throws -> URL {
        let mapURL = try mapURL(id: id)
        let mapData = try NSKeyedArchiver.archivedData(withRootObject: map, requiringSecureCoding: true)
        try mapData.write(to: mapURL, options: .atomic)

        let itemsData = try JSONEncoder().encode(items)
        try itemsData.write(to: itemsURL(id: id), options: .atomic)
        return mapURL
    }

    static func loadMap(id: UUID) throws -> ARWorldMap {
        let data = try Data(contentsOf: mapURL(id: id))
        guard let map = try NSKeyedUnarchiver.unarchivedObject(ofClass: ARWorldMap.self, from: data) else {
            throw NSError(domain: "WorldMapStore", code: -1,
                          userInfo: [NSLocalizedDescriptionKey: "Failed to decode ARWorldMap"])
        }
        return map
    }

    static func loadItems(id: UUID) throws -> [PlacedItemRecord] {
        let url = try itemsURL(id: id)
        guard FileManager.default.fileExists(atPath: url.path) else { return [] }
        let data = try Data(contentsOf: url)
        return try JSONDecoder().decode([PlacedItemRecord].self, from: data)
    }

    static func delete(id: UUID) {
        for url in [try? mapURL(id: id), try? itemsURL(id: id)].compactMap({ $0 }) {
            try? FileManager.default.removeItem(at: url)
        }
    }
}
