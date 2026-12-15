import Foundation
import UIKit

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

struct MVDHVKDocumentRef: Codable, Hashable, Identifiable {
    var id: String
    var type: String
    var url: String
    var ata: String = ""
    var subAta: String = ""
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
    var locationName: String
    var contextLocationName: String
    var partName: String
    var documentIds: [String]
    var layerScores: [MVDHVKLayer: Double]
    var fusedScore: Double
}

/// The evidence shown to the mechanic is deliberately derived from the
/// hierarchy, not from a free-text label. This keeps the visual context
/// deterministic and auditable.
struct MVDHVKContextOverlay: Hashable {
    var aircraftModel: String
    var location: String
    var context: String
    var component: String
    var document: String
    var layers: [MVDHVKLayer: Double]
    var fusedScore: Double

    var path: [String] {
        [location, context, component].filter { !$0.isEmpty }
    }
}

/// Local multimodal query contract. The image vectors are produced by the
/// bundled ONNX encoder; the semantic vector is generated locally from the
/// search text. No external model, API or Ollama process is involved.
struct MVDHVKMultimodalQuery {
    let contextImage: [Float]
    let extractedImage: [Float]?
    let semantic: [Float]?

    static func make(context: [Float], extracted: [Float]?, text: String) -> MVDHVKMultimodalQuery {
        MVDHVKMultimodalQuery(contextImage: context,
                              extractedImage: extracted,
                              semantic: text.isEmpty ? nil : MVDHVKSemanticEncoder.vector(for: text))
    }
}

enum MVDHVKSemanticEncoder {
    static func vector(for text: String) -> [Float] {
        var vector = Array(repeating: Float(0), count: 128)
        for token in text.uppercased().split(whereSeparator: { !$0.isLetter && !$0.isNumber }) {
            var hash = UInt64(1469598103934665603)
            for byte in token.utf8 { hash = (hash ^ UInt64(byte)) &* 1099511628211 }
            vector[Int(hash % 128)] += 1
        }
        let norm = sqrt(vector.reduce(0) { $0 + $1 * $1 })
        return norm > 0 ? vector.map { $0 / norm } : vector
    }
}

/// Contextual Fusion Engine. Missing layers are renormalized instead of
/// being treated as zero, while a present LE/CE mismatch reduces confidence.
enum MVDHVKContextualFusionEngine {
    private static let weights: [MVDHVKLayer: Double] = [.LE: 0.15, .CE: 0.25, .PE: 0.45, .SE: 0.15]

    static func fuse(_ scores: [MVDHVKLayer: Double]) -> Double {
        let available = scores.keys.reduce(0) { $0 + (weights[$1] ?? 0) }
        guard available > 0 else { return -1 }
        let weighted = scores.reduce(0) { $0 + ($1.value * (weights[$1.key] ?? 0)) }
        var result = weighted / available
        if let le = scores[.LE], let ce = scores[.CE], le < 0.15, ce > 0.75 { result *= 0.70 }
        if let pe = scores[.PE], let le = scores[.LE], pe > 0.80, le < 0.15 { result *= 0.70 }
        return result
    }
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
                               locationName: locations[relation.locationId]?.locationName ?? relation.locationId,
                               contextLocationName: relation.layers[.CE]?.first(where: { !$0.contextLocationName.isEmpty })?.contextLocationName ?? "",
                               partName: relation.layers[.PE]?.first(where: { !$0.partName.isEmpty })?.partName ?? "",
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
        MVDHVKContextualFusionEngine.fuse(scores)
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

/// V14 trainer persistence. It writes additive, Android-compatible sidecars
/// and never removes existing vectors, documents or graph relations.
enum MVDHVKTrainingStore {
    static func saveLayer(
        payload: MVDTrainingPayload,
        layer: MVDHVKLayer,
        location: MVDHVKLocationOption,
        customer: String,
        manufacturer: String,
        model: String,
        aircraftNose: String,
        images: [UIImage],
        imageFiles: [String],
        documents: [MVDHVKDocumentRef]
    ) async throws -> MVDTrainingPayload {
        let vectors = images.compactMap { MVDOnnxEmbedding.shared.vector(for: $0) }
        guard !vectors.isEmpty else { throw MVDHVKTrainingError.noEmbeddings }
        let root = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("TrainingData", isDirectory: true)
            .appendingPathComponent(customer, isDirectory: true)
            .appendingPathComponent(manufacturer, isDirectory: true)
            .appendingPathComponent(model, isDirectory: true)
        let trainingId = payload.hvkTrainingId ?? "TRN-\(UUID().uuidString.replacingOccurrences(of: "-", with: "").prefix(12))"
        let locationDirectory = root.appendingPathComponent("_HVK/Locations/\(location.id)", isDirectory: true)
        let trainingDirectory = root.appendingPathComponent("_HVK/Trainings/\(trainingId)", isDirectory: true)
        try FileManager.default.createDirectory(at: locationDirectory, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: trainingDirectory, withIntermediateDirectories: true)

        if layer == .LE {
            try mergeVectors(
                at: locationDirectory.appendingPathComponent("location.json"),
                fields: [
                    "schemaVersion": 1,
                    "locationId": location.id,
                    "locationName": location.name,
                    "customer": customer,
                    "manufacturer": manufacturer,
                    "model": model,
                    "aircraftNose": aircraftNose,
                    "vectors": vectors,
                    "sourceIds": imageFiles
                ]
            )
        }

        let sidecar = trainingDirectory.appendingPathComponent("\(layer.rawValue).json")
        try mergeVectors(
            at: sidecar,
            fields: [
                "schemaVersion": 1,
                "layer": layer.rawValue,
                "ownerId": trainingId,
                "locationId": location.id,
                "partName": payload.partName,
                "vectors": vectors,
                "sourceIds": imageFiles,
                "documentIds": documents.map(\.id),
                "createdAtEpochMs": Int64(Date().timeIntervalSince1970 * 1000)
            ]
        )

        try updateKnowledgeGraph(root: root, trainingId: trainingId, location: location,
                                 payload: payload, documents: documents)

        var enriched = payload
        enriched.hvkSchemaVersion = 1
        enriched.hvkTrainingId = trainingId
        enriched.hvkDocumentId = documents.first?.id
        enriched.sharedLocationId = location.id
        enriched.locationName = location.name
        var states = enriched.hvkLayerStates ?? [:]
        states[layer.rawValue] = "READY"
        if states["SE"] == nil { states["SE"] = "PENDING" }
        enriched.hvkLayerStates = states
        enriched.hvkDocuments = documents
        enriched.imageEmbeddings = vectors
        return enriched
    }

    /// SE is text/metadata derived and is generated automatically when the
    /// trainer saves the component, without requiring another photo pass.
    static func saveSemanticLayer(payload: MVDTrainingPayload, location: MVDHVKLocationOption,
                                  root: URL, documents: [MVDHVKDocumentRef]) throws -> MVDTrainingPayload {
        guard let trainingId = payload.hvkTrainingId else { throw MVDHVKTrainingError.missingTrainingId }
        let text = [payload.partName, payload.description, payload.ataChapter, payload.subAta,
                    payload.manualType, documents.map(\.id).joined(separator: " ")].joined(separator: " ")
        let vector = semanticVector(text)
        let directory = root.appendingPathComponent("_HVK/Trainings/\(trainingId)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try mergeVectors(at: directory.appendingPathComponent("SE.json"), fields: [
            "schemaVersion": 1, "layer": "SE", "ownerId": trainingId,
            "locationId": location.id, "vectors": [vector], "sourceIds": ["SEMANTIC"]
        ])
        var enriched = payload
        enriched.hvkSemanticFingerprint = SHA256Fingerprint.make(text)
        enriched.hvkSemanticEmbedding = vector
        var states = enriched.hvkLayerStates ?? [:]
        states["SE"] = "READY"
        enriched.hvkLayerStates = states
        return enriched
    }

    private static func mergeVectors(at url: URL, fields: [String: Any]) throws {
        var object = (try? JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any]) ?? [:]
        for (key, value) in fields {
            if key == "vectors" {
                let old = vectorArrays(object["vectors"])
                let added = vectorArrays(value)
                object[key] = old + added
            } else if key == "sourceIds" {
                let old = object[key] as? [String] ?? []
                let added = value as? [String] ?? []
                object[key] = Array(NSOrderedSet(array: old + added))
            } else {
                object[key] = value
            }
        }
        let data = try JSONSerialization.data(withJSONObject: object, options: [.prettyPrinted, .sortedKeys])
        try data.write(to: url, options: .atomic)
    }

    private static func vectorArrays(_ value: Any?) -> [[Float]] {
        if let nested = value as? [[Float]] { return nested }
        if let nested = value as? [[Any]] { return nested.map { $0.compactMap { ($0 as? NSNumber)?.floatValue } }.filter { !$0.isEmpty } }
        return []
    }

    private static func updateKnowledgeGraph(root: URL, trainingId: String, location: MVDHVKLocationOption,
                                             payload: MVDTrainingPayload, documents: [MVDHVKDocumentRef]) throws {
        let directory = root.appendingPathComponent("_HVK/KnowledgeGraph", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let url = directory.appendingPathComponent("engineering_graph.json")
        var graph = (try? JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any]) ?? [
            "schemaVersion": 1, "nodes": [[String: Any]](), "relations": [[String: Any]]()
        ]
        var nodes = graph["nodes"] as? [[String: Any]] ?? []
        var relations = graph["relations"] as? [[String: Any]] ?? []
        func node(_ id: String, _ type: String, _ label: String) {
            guard !nodes.contains(where: { ($0["id"] as? String) == id }) else { return }
            nodes.append(["id": id, "type": type, "label": label,
                          "customer": payload.customerCode, "model": payload.model])
        }
        node("location:\(location.id)", "LOCATION", location.name)
        node("training:\(trainingId)", "HVK_TRAINING", payload.partName)
        for document in documents { node("document:\(document.id)", "DOCUMENT", document.type) }
        relations.removeAll { ($0["from"] as? String) == "training:\(trainingId)" && ($0["type"] as? String) == "AT_LOCATION" }
        relations.append(["from": "training:\(trainingId)", "to": "location:\(location.id)", "type": "AT_LOCATION"])
        for document in documents {
            relations.append(["from": "training:\(trainingId)", "to": "document:\(document.id)", "type": "USES_DOCUMENT"])
        }
        graph["nodes"] = nodes
        graph["relations"] = relations
        let data = try JSONSerialization.data(withJSONObject: graph, options: [.prettyPrinted, .sortedKeys])
        try data.write(to: url, options: .atomic)
    }

    private static func semanticVector(_ text: String) -> [Float] {
        var vector = Array(repeating: Float(0), count: 128)
        for token in text.uppercased().split(whereSeparator: { !$0.isLetter && !$0.isNumber }) {
            var hash = UInt64(1469598103934665603)
            for byte in token.utf8 { hash = (hash ^ UInt64(byte)) &* 1099511628211 }
            vector[Int(hash % 128)] += 1
        }
        let norm = sqrt(vector.reduce(0) { $0 + $1 * $1 })
        return norm > 0 ? vector.map { $0 / norm } : vector
    }
}

enum MVDHVKTrainingError: LocalizedError {
    case noEmbeddings, missingTrainingId
    var errorDescription: String? {
        switch self { case .noEmbeddings: return "No local image embedding was generated."; case .missingTrainingId: return "HVK training ID is missing." }
    }
}

private enum SHA256Fingerprint {
    static func make(_ value: String) -> String {
        var hash = UInt64(1469598103934665603)
        for byte in value.utf8 { hash = (hash ^ UInt64(byte)) &* 1099511628211 }
        return String(format: "%016llx", hash)
    }
}

private extension String {
    var nilIfEmpty: String? { isEmpty ? nil : self }
}
