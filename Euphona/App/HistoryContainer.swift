import Observation
import EuphonaKit
import SwiftData

@MainActor @Observable
final class HistoryContainer {
    private(set) var container: ModelContainer
    private(set) var syncs: Bool
    private(set) var isTemporary = false

    init(syncs: Bool) {
        self.syncs = syncs
        (container, isTemporary) = Self.make(syncs: syncs)
    }

    func setSyncs(_ syncs: Bool) {
        guard syncs != self.syncs else { return }
        self.syncs = syncs
        (container, isTemporary) = Self.make(syncs: syncs)
    }

    private static func make(syncs: Bool) -> (ModelContainer, temporary: Bool) {
        let schema = Schema(HistorySchema.models)
        var configurations = [ModelConfiguration(schema: schema, cloudKitDatabase: .none)]
        if syncs { configurations.insert(ModelConfiguration(schema: schema, cloudKitDatabase: .automatic), at: 0) }
        for configuration in configurations {
            if let container = try? ModelContainer(for: schema, configurations: configuration) { return (container, false) }
        }
        let memory = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true)
        return ((try? ModelContainer(for: schema, configurations: memory))!, true)
    }
}
