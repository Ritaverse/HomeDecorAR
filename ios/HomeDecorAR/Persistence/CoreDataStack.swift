import CoreData

final class CoreDataStack {
    static let shared = CoreDataStack()

    let container: NSPersistentContainer

    private init() {
        container = NSPersistentContainer(name: "SavedScene", managedObjectModel: Self.model)
        container.loadPersistentStores { _, error in
            if let error { fatalError("Core Data failed: \(error)") }
        }
        container.viewContext.automaticallyMergesChangesFromParent = true
    }

    /// Programmatic Core Data model — avoids checking an `.xcdatamodeld` bundle into source.
    /// To edit visually instead, replace this with a `momd` resource and pass `name:` only.
    private static let model: NSManagedObjectModel = {
        let model = NSManagedObjectModel()
        let entity = NSEntityDescription()
        entity.name = "SavedScene"
        entity.managedObjectClassName = NSStringFromClass(SavedScene.self)

        func attr(_ name: String, _ type: NSAttributeType, optional: Bool = true) -> NSAttributeDescription {
            let a = NSAttributeDescription()
            a.name = name; a.attributeType = type; a.isOptional = optional
            return a
        }

        entity.properties = [
            attr("id", .UUIDAttributeType),
            attr("name", .stringAttributeType),
            attr("createdAt", .dateAttributeType),
            attr("worldMapPath", .stringAttributeType),
            attr("thumbnail", .binaryDataAttributeType),
        ]
        model.entities = [entity]
        return model
    }()
}

@objc(SavedScene)
final class SavedScene: NSManagedObject, Identifiable {
    @NSManaged var id: UUID?
    @NSManaged var name: String?
    @NSManaged var createdAt: Date?
    @NSManaged var worldMapPath: String?
    @NSManaged var thumbnail: Data?
}

extension SavedScene {
    static func fetchRequest() -> NSFetchRequest<SavedScene> {
        NSFetchRequest<SavedScene>(entityName: "SavedScene")
    }
}
