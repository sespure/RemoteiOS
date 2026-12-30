// Copyright (c) 2026 RemoteiOS Contributors
// SPDX-License-Identifier: AGPL-3.0-or-later

import AppIntents
import Foundation

/// A TV value that can travel with a user-configured intent without reading app storage.
/// The Personal Team build intentionally has no shared container for profile lookup.
struct TVAppEntity: AppEntity, Codable, Hashable, Sendable {
    static let typeDisplayRepresentation = TypeDisplayRepresentation(name: "TV")
    static let defaultQuery = TVAppEntityQuery()

    var id: String
    var name: String
    var staticIP: String
    var macAddress: String

    var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(title: "\(name)")
    }

    init(id: String, name: String, staticIP: String, macAddress: String) {
        self.id = id
        self.name = name
        self.staticIP = staticIP
        self.macAddress = macAddress
    }
}

/// No profile suggestions are exposed: app and extension preferences are deliberately isolated.
struct TVAppEntityQuery: EntityQuery {
    func entities(for identifiers: [String]) async throws -> [TVAppEntity] {
        []
    }

    func suggestedEntities() async throws -> [TVAppEntity] {
        []
    }
}
