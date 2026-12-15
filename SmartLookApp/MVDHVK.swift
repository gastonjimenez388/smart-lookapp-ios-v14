import Foundation

// MARK: - Hierarchical Visual Knowledge (HVK)

/// Stable levels shared by Android and iOS.  The enum is deliberately kept
/// independent from the UI so the same payload can be exchanged with the hub.
enum MVDHVKLayer: String, Codable, CaseIterable {
    case LE, CE, PE, SE
}

struct MVDHVKLocationOption: Identifiable, Hashable, Codable {
    let id: String
    let name: String
    let group: String
}

/// Controlled vocabulary.  Trainers choose one of these identifiers; they do
/// not create synonyms that could split the same aircraft location.
enum MVDHVKLocationCatalog {
    static let all: [MVDHVKLocationOption] = [
        ("LOC-AIRCRAFT", "AIRCRAFT", "AIRCRAFT"),
        ("LOC-NOSE", "NOSE", "FUSELAGE"),
        ("LOC-FWD-FUSELAGE", "FWD FUSELAGE", "FUSELAGE"),
        ("LOC-MID-FUSELAGE", "MID FUSELAGE", "FUSELAGE"),
        ("LOC-AFT-FUSELAGE", "AFT FUSELAGE", "FUSELAGE"),
        ("LOC-TAIL", "TAIL", "FUSELAGE"),
        ("LOC-LH-WING", "LH WING", "WINGS"),
        ("LOC-RH-WING", "RH WING", "WINGS"),
        ("LOC-LH-WING-TIP", "LH WING TIP", "WINGS"),
        ("LOC-RH-WING-TIP", "RH WING TIP", "WINGS"),
        ("LOC-LH-FLAP", "LH FLAP", "FLIGHT CONTROLS"),
        ("LOC-RH-FLAP", "RH FLAP", "FLIGHT CONTROLS"),
        ("LOC-LH-SPOILER", "LH SPOILER", "FLIGHT CONTROLS"),
        ("LOC-RH-SPOILER", "RH SPOILER", "FLIGHT CONTROLS"),
        ("LOC-LH-AILERON", "LH AILERON", "FLIGHT CONTROLS"),
        ("LOC-RH-AILERON", "RH AILERON", "FLIGHT CONTROLS"),
        ("LOC-LH-ENGINE", "LH ENGINE", "PROPULSION"),
        ("LOC-RH-ENGINE", "RH ENGINE", "PROPULSION"),
        ("LOC-LH-MAIN-LANDING-GEAR", "LH MAIN LANDING GEAR", "LANDING GEAR"),
        ("LOC-RH-MAIN-LANDING-GEAR", "RH MAIN LANDING GEAR", "LANDING GEAR"),
        ("LOC-NOSE-LANDING-GEAR", "NOSE LANDING GEAR", "LANDING GEAR"),
        ("LOC-FLIGHT-DECK", "FLIGHT DECK", "INTERIOR"),
        ("LOC-MAIN-CABIN", "MAIN CABIN", "INTERIOR"),
        ("LOC-VERTICAL-STABILIZER", "VERTICAL STABILIZER", "TAIL")
    ].map { MVDHVKLocationOption(id: $0.0, name: $0.1, group: $0.2) }

    static func find(_ id: String) -> MVDHVKLocationOption? {
        all.first { $0.id.caseInsensitiveCompare(id) == .orderedSame }
    }
}

struct MVDHVKLayerSnapshot: Codable, Hashable {
    var layer: MVDHVKLayer
    var ownerId: String
    var locationId: String
    var contextLocationId: String = ""
    var contextLocationName: String = ""
    var partName: String = ""
    var vectors: [[Float]] = []
    var sourceIds: [String] = []
}

struct MVDHVKLocationRecord: Codable, Hashable {
    var schemaVersion: Int = 1
    var locationId: String
    var locationName: String
    var customer: String = ""
    var manufacturer: String = ""
    var model: String = ""
    var vectors: [[Float]] = []
    var sourceIds: [String] = []
}

/// A relation is the unit consumed by the hierarchical search: one training,
/// one canonical location, and one or more manuals/documents.
struct MVDHVKTrainingRelation: Hashable {
    var trainingId: String
    var locationId: String
    var documentIds: Set<String> = []
    var layers: [MVDHVKLayer: [MVDHVKLayerSnapshot]] = [:]
}

/// Shared location context carried across Training, Search and Mate.  The
/// session is local to the aircraft/model/customer scope and never replaces a
/// canonical location ID with a free-text synonym.
struct MVDHVKLocationSession: Codable, Hashable {
    var sessionId: String
    var locationId: String
    var locationName: String
    var customer: String
    var manufacturer: String
    var model: String
    var aircraftNose: String
    var createdAtEpochMs: Int64
}

enum MVDHVKLocationSessionStore {
    private static var url: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("SmartLookApp", isDirectory: true)
            .appendingPathComponent("active_hvk_location_session.json")
    }

    static func save(_ session: MVDHVKLocationSession) {
        let folder = url.deletingLastPathComponent()
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        guard let data = try? JSONEncoder().encode(session) else { return }
        try? data.write(to: url, options: .atomic)
    }

    static func load() -> MVDHVKLocationSession? {
        guard let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode(MVDHVKLocationSession.self, from: data)
    }
}

struct MVDHVKMatch: Hashable {
    var trainingId: String
    var locationId: String
    var documentIds: [String]
    var layerScores: [MVDHVKLayer: Double]
    var fusedScore: Double
}

/// Reader for the complete local HVK hierarchy.  It never replaces previous
/// vectors: every sidecar and every location record contributes candidates.
final class MVDHVKIndex {
    private(set) var locations: [String: MVDHVKLocationRecord] = [:]
    private(set) var trainings: [String: MVDHVKTrainingRelation] = [:]

    var summary: String { "locations=\(locations.count), trainings=\(trainings.count)" }

    func reset() {
        locations.removeAll()
        trainings.removeAll()
    }

    func load(root: URL, customer: String, manufacturer: String, model: String) {
        let base = root
            .appendingPathComponent("TrainingData", isDirectory: true)
            .appendingPathComponent(customer, isDirectory: true)
            .appendingPathComponent(manufacturer, isDirectory: true)
            .appendingPathComponent(model, isDirectory: true)
        guard let files = FileManager.default.enumerator(at: base, includingPropertiesForKeys: nil) else { return }
        for case let url as URL in files where url.pathExtension.lowercased() == "json" {
            ingest(url)
        }
    }

    /// Links the JSON training records with their sidecar relation without
    /// discarding any vectors already loaded from the HVK hierarchy.
    func attach(payloads: [MVDTrainingPayload]) {
        for payload in payloads {
            guard let trainingId = payload.hvkTrainingId?.nilIfEmpty,
                  let locationId = payload.sharedLocationId?.nilIfEmpty else { continue }
            var relation = trainings[trainingId] ?? MVDHVKTrainingRelation(trainingId: trainingId, locationId: locationId)
            if relation.locationId.isEmpty { relation.locationId = locationId }
            let documentId = payload.hvkDocumentId ?? "(payload.ucid):(payload.manualType)"
            if !documentId.isEmpty { relation.documentIds.insert(documentId) }
            trainings[trainingId] = relation
        }
    }

    /// Hierarchical fusion: LE establishes the aircraft zone, CE refines the
    /// context, PE identifies the component and SE contributes when supplied.
    func search(context: [Float], extracted: [Float]?, semantic: [Float]? = nil,
                manual: String? = nil, limit: Int = 10) -> [MVDHVKMatch] {
        trainings.values.compactMap { relation in
            let scores = scores(for: relation, context: context, extracted: extracted, semantic: semantic)
            guard !scores.isEmpty else { return nil }
            let fused = weightedFusion(scores)
            guard fused.isFinite else { return nil }
            _ = manual // document filtering is applied by the owning payload index.
            return MVDHVKMatch(trainingId: relation.trainingId,
                               locationId: relation.locationId,
                               documentIds: relation.documentIds.sorted(),
                               layerScores: scores,
                               fusedScore: fused)
        }
        .sorted { $0.fusedScore > $1.fusedScore }
        .prefix(limit)
        .map { $0 }
    }

    private func ingest(_ url: URL) {
        guard let data = try? Data(contentsOf: url),
              let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return }
        let name = url.lastPathComponent.lowercased()
        if name == "location.json" {
            let id = string(object, "locationId") ?? string(object, "id") ?? ""
            guard !id.isEmpty else { return }
            locations[id] = MVDHVKLocationRecord(
                locationId: id,
                locationName: string(object, "locationName") ?? string(object, "name") ?? id,
                customer: string(object, "customer") ?? "",
                manufacturer: string(object, "manufacturer") ?? "",
                model: string(object, "model") ?? "",
                vectors: vectors(object["vectors"] ?? object["embeddings"]),
                sourceIds: strings(object["sourceIds"])
            )
            return
        }
        guard let layer = MVDHVKLayer(rawValue: name.replacingOccurrences(of: ".json", with: "").uppercased()) else { return }
        let owner = string(object, "ownerId") ?? string(object, "trainingId") ?? ""
        guard !owner.isEmpty else { return }
        let locationId = string(object, "locationId") ?? ""
        var relation = trainings[owner] ?? MVDHVKTrainingRelation(trainingId: owner, locationId: locationId)
        if relation.locationId.isEmpty { relation.locationId = locationId }
        relation.layers[layer, default: []].append(MVDHVKLayerSnapshot(
            layer: layer,
            ownerId: owner,
            locationId: locationId,
            contextLocationId: string(object, "contextLocationId") ?? "",
            contextLocationName: string(object, "contextLocationName") ?? "",
            partName: string(object, "partName") ?? "",
            vectors: vectors(object["vectors"] ?? object["embeddings"]),
            sourceIds: strings(object["sourceIds"])
        ))
        trainings[owner] = relation
    }

    private func scores(for relation: MVDHVKTrainingRelation, context: [Float], extracted: [Float]?, semantic: [Float]?) -> [MVDHVKLayer: Double] {
        var result: [MVDHVKLayer: Double] = [:]
        if let location = locations[relation.locationId], let best = location.vectors.map({ MVDOnnxEmbedding.cosine(context, $0) }).max() {
            result[.LE] = best
        }
        if let best = relation.layers[.CE]?.flatMap({ $0.vectors }).map({ MVDOnnxEmbedding.cosine(context, $0) }).max() {
            result[.CE] = best
        }
        if let extracted, let best = relation.layers[.PE]?.flatMap({ $0.vectors }).map({ MVDOnnxEmbedding.cosine(extracted, $0) }).max() {
            result[.PE] = best
        }
        if let semantic, let best = relation.layers[.SE]?.flatMap({ $0.vectors }).map({ MVDOnnxEmbedding.cosine(semantic, $0) }).max() {
            result[.SE] = best
        }
        return result
    }

    private func weightedFusion(_ scores: [MVDHVKLayer: Double]) -> Double {
        let weights: [MVDHVKLayer: Double] = [.LE: 0.15, .CE: 0.25, .PE: 0.45, .SE: 0.15]
        let available = scores.keys.reduce(0) { $0 + (weights[$1] ?? 0) }
        guard available > 0 else { return -1 }
        return scores.reduce(0) { $0 + ($1.value * (weights[$1.key] ?? 0)) } / available
    }

    private func string(_ object: [String: Any], _ key: String) -> String? {
        (object[key] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines).nilIfEmpty
    }

    private func strings(_ value: Any?) -> [String] { (value as? [String]) ?? [] }

    private func vectors(_ value: Any?) -> [[Float]] {
        if let nested = value as? [[Any]] { return nested.map { $0.compactMap { ($0 as? NSNumber)?.floatValue } }.filter { !$0.isEmpty } }
        if let flat = value as? [Any] { return [flat.compactMap { ($0 as? NSNumber)?.floatValue }].filter { !$0.isEmpty } }
        return []
    }
}

private extension String {
    var nilIfEmpty: String? { isEmpty ? nil : self }
}
