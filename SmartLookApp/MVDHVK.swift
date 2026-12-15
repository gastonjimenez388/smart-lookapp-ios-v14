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

struct MVDHVKContextOption: Identifiable, Hashable, Codable {
    let id: String
    let name: String
}

enum MVDHVKContextCatalog {
    static let all: [MVDHVKContextOption] = [
        "LH WING TIP", "RH WING TIP",
        "AILERON 1", "AILERON 2", "AILERON 3", "AILERON 4", "AILERON 5", "AILERON 6",
        "SPOILER 1", "SPOILER 2", "SPOILER 3", "SPOILER 4", "SPOILER 5", "SPOILER 6", "SPOILER 7",
        "SPOILER 8", "SPOILER 9", "SPOILER 10", "SPOILER 11", "SPOILER 12", "SPOILER 13", "SPOILER 14",
        "SLAT 1", "SLAT 2", "SLAT 3", "SLAT 4", "SLAT 5", "SLAT 6", "SLAT 7", "SLAT 8",
        "UPPER RUDDER", "LOWER RUDDER", "PITOT 1", "PITOT 2", "PITOT 3",
        "STATIC PORT RH FUSELAGE", "STATIC PORT LH FUSELAGE", "STATIC PORT RH ENG", "STATIC PORT LH ENG",
        "WATER SERVICE STATION", "WASTE SERVICE STATION", "E/E BAY DOOR FWD", "E/E BAY DOOR AFT",
        "LEFT FORWARD WINDSHIELD", "RH FWD WINDSHIELD", "LEFT OUTBOARD FORWARD WINDOW", "RH OUTBOARD FORWARD WINDOW",
        "LEFT SLIDING WINDOW", "RH SLIDING WINDOW"
    ].map { MVDHVKContextOption(id: $0.replacingOccurrences(of: " ", with: "-"), name: $0) }
}

struct MVDHVKDocumentRef: Codable, Hashable, Identifiable {
    var id: String
    var type: String
    var url: String
    var ata: String = ""
    var subAta: String = ""
    var magicWandTarget: String? = nil
    var isMagicWandEnabled: Bool? = nil
    var semanticEmbedding: [Float]? = nil

    enum CodingKeys: String, CodingKey { case id, type, url, label, ata, subAta, subATA, magicWandTarget, isMagicWandEnabled, semanticEmbedding }

    init(id: String, type: String, url: String, ata: String = "", subAta: String = "",
         magicWandTarget: String? = nil, isMagicWandEnabled: Bool? = nil,
         semanticEmbedding: [Float]? = nil) {
        self.id = id; self.type = type; self.url = url; self.ata = ata; self.subAta = subAta
        self.magicWandTarget = magicWandTarget; self.isMagicWandEnabled = isMagicWandEnabled
        self.semanticEmbedding = semanticEmbedding
    }

    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        id = try values.decodeIfPresent(String.self, forKey: .id) ?? UUID().uuidString
        type = try values.decodeIfPresent(String.self, forKey: .type) ?? ""
        if let decodedURL = try values.decodeIfPresent(String.self, forKey: .url) {
            url = decodedURL
        } else {
            url = try values.decodeIfPresent(String.self, forKey: .label) ?? ""
        }
        ata = try values.decodeIfPresent(String.self, forKey: .ata) ?? ""
        if let decodedSubAta = try values.decodeIfPresent(String.self, forKey: .subAta) {
            subAta = decodedSubAta
        } else {
            subAta = try values.decodeIfPresent(String.self, forKey: .subATA) ?? ""
        }
        magicWandTarget = try values.decodeIfPresent(String.self, forKey: .magicWandTarget)
        isMagicWandEnabled = try values.decodeIfPresent(Bool.self, forKey: .isMagicWandEnabled)
        semanticEmbedding = try values.decodeIfPresent([Float].self, forKey: .semanticEmbedding)
    }

    func encode(to encoder: Encoder) throws {
        var values = encoder.container(keyedBy: CodingKeys.self)
        try values.encode(id, forKey: .id)
        try values.encode(type, forKey: .type)
        try values.encode(url, forKey: .url)
        try values.encode(ata, forKey: .ata)
        try values.encode(subAta, forKey: .subAta)
        try values.encodeIfPresent(magicWandTarget, forKey: .magicWandTarget)
        try values.encodeIfPresent(isMagicWandEnabled, forKey: .isMagicWandEnabled)
        try values.encodeIfPresent(semanticEmbedding, forKey: .semanticEmbedding)
    }
}

enum MVDHVKSourceRole: String, Codable {
    case context = "CONTEXT"
    case leReference = "LE_REFERENCE"
    case peTarget = "PE_TARGET"
}

struct MVDHVKEmbeddingRecord: Codable, Hashable {
    var level: MVDHVKLayer
    var vector: [Float] = []
    var modelId: String = ""
    var sourceId: String = ""
    var sourceRole: MVDHVKSourceRole? = nil
    var contextSourceId: String = ""
    var state: String? = "READY"
    var createdAtEpochMs: Int64 = 0
}

struct MVDHVKWarning: Codable, Hashable {
    var code: String
    var enabled: Bool = false
    var reference: String = ""
}

struct MVDHVKGraphNode: Codable, Hashable {
    var id: String
    var type: String
    var label: String
    var ata: String? = nil
    var subAta: String? = nil
    var locationId: String? = nil
    var aircraftNose: String? = nil
}

struct MVDHVKGraphRelation: Codable, Hashable {
    var id: String
    var fromNodeId: String
    var toNodeId: String
    var relationType: String
    var confidence: Double = 1
    var isBidirectional: Bool = true
}

struct MVDHVKEngineeringGraph: Codable, Hashable {
    var nodes: [MVDHVKGraphNode] = []
    var relations: [MVDHVKGraphRelation] = []
    var schemaVersion: Int = 1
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
    var sourceRole: MVDHVKSourceRole? = nil
    var contextSourceId: String = ""
    var state: String = "READY"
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
    var embeddings: [MVDHVKEmbeddingRecord]? = nil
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

/// Context Intelligence Layer: converts the hierarchical evidence into one
/// auditable navigation path. It never invents a missing layer and never
/// replaces the canonical LocationID with free text.
enum MVDHVKContextIntelligenceLayer {
    static func overlay(model: String, match: MVDHVKMatch) -> MVDHVKContextOverlay {
        MVDHVKContextOverlay(
            aircraftModel: model,
            location: match.locationName,
            context: match.contextLocationName,
            component: match.partName,
            document: match.documentIds.first ?? "",
            layers: match.layerScores,
            fusedScore: match.fusedScore
        )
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

struct MVDAdaptiveLearningState: Codable {
    var schemaVersion: Int = 1
    var weights: [Float] = [0.15, 0.25, 0.45, 0.15]
    var bias: Float = 0
    var firstMoment: [Float] = [0, 0, 0, 0]
    var secondMoment: [Float] = [0, 0, 0, 0]
    var biasFirstMoment: Float = 0
    var biasSecondMoment: Float = 0
    var step: Int = 0
}

struct MVDHVKNeuralSample: Codable, Hashable {
    var trainingId: String
    var customerCode: String
    var manufacturer: String
    var aircraftModel: String
    var locationId: String
    var documentId: String
    var featureVector: [Float]
    var label: Float
    var createdAtEpochMs: Int64
}

/// iOS-compatible customer-scoped manifest. It is intentionally explicit
/// about its input contract so the server never mistakes this four-feature
/// reranker for Android's 3840-input classifier.
struct MVDHVKNeuralManifest: Codable {
    var schemaVersion: Int = 3
    var manifestType: String = "MODEL_CONFIG_CUSTOMER_RERANKER"
    var sharingScope: String = "CUSTOMER"
    var customerCode: String
    var manufacturer: String
    var aircraftModel: String
    var inputSize: Int = 4
    var hiddenSize: Int = 0
    var labels: [String] = MVDHVKLayer.allCases.map(\.rawValue)
    var samples: [MVDHVKNeuralSample] = []
    var rehearsalCapacity: Int = 256
    var lastStep: Int = 0
    var updatedAtEpochMs: Int64 = 0
}

struct MVDRehearsalSample: Codable {
    var timestamp: Int64
    var scope: String
    var trainingId: String
    var features: [Float]
    var label: Float
    var loss: Float
}

/// Local adaptive learning. Feedback changes the scope's ranking parameters,
/// never blacklists an image/training and never deletes the original HVK data.
final class MVDAdaptiveLearningEngine {
    static let shared = MVDAdaptiveLearningEngine()
    private let lock = NSLock()
    private let learningRate: Float = 0.015
    private let beta1: Float = 0.9
    private let beta2: Float = 0.999
    private let epsilon: Float = 0.000001
    private let bufferLimit = 256
    private let replayCount = 4
    private init() {}

    func adjustedScore(scope: String, raw: Double, layerScores: [MVDHVKLayer: Double]) -> Double {
        let features = Self.features(layerScores)
        let state = withState(scope) { $0 }
        let learned = Double(Self.relu(Self.dot(state.weights, features) + state.bias))
        return max(-1, min(1, raw + ((learned - 0.5) * 0.20)))
    }

    func recordFeedback(scope: String, trainingId: String, match: MVDHVKMatch, positive: Bool) {
        let features = Self.features(match.layerScores)
        let label: Float = positive ? 1 : 0
        lock.lock()
        defer { lock.unlock() }
        var state = readState(scope)
        if let data = try? JSONEncoder().encode(state) {
            let url = rollbackURL(scope: scope)
            try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try? data.write(to: url, options: .atomic)
        }

        // Rehearsal protects prior learning from catastrophic forgetting.
        let oldSamples = readBuffer(scope).suffix(replayCount)
        for sample in oldSamples { apply(sample.features, label: sample.label, to: &state) }
        let before = Self.relu(Self.dot(state.weights, features) + state.bias)
        apply(features, label: label, to: &state)
        let loss = (before - label) * (before - label)
        writeState(state, scope: scope)
        appendHistory(MVDRehearsalSample(timestamp: Int64(Date().timeIntervalSince1970 * 1000),
                                         scope: scope, trainingId: trainingId,
                                         features: features, label: label, loss: loss), scope: scope)
        updateManifest(scope: scope, trainingId: trainingId, match: match,
                       features: features, label: label, step: state.step)
    }

    /// Restores the last pre-update state for this isolated scope. The
    /// original feedback history and HVK vectors remain untouched.
    func rollbackLast(scope: String) {
        lock.lock(); defer { lock.unlock() }
        let url = rollbackURL(scope: scope)
        guard let data = try? Data(contentsOf: url),
              let snapshot = try? JSONDecoder().decode(MVDAdaptiveLearningState.self, from: data) else { return }
        writeState(snapshot, scope: scope)
    }

    private func apply(_ features: [Float], label: Float, to state: inout MVDAdaptiveLearningState) {
        guard features.count == 4, state.weights.count == 4 else { return }
        let z = Self.dot(state.weights, features) + state.bias
        let prediction = Self.relu(z)
        let error = prediction - label
        let derivative: Float = z > 0 ? 1 : 0
        let gradient = error * derivative
        state.step += 1
        let step = Float(state.step)
        for index in 0..<4 {
            let g = gradient * features[index]
            state.firstMoment[index] = beta1 * state.firstMoment[index] + (1 - beta1) * g
            state.secondMoment[index] = beta2 * state.secondMoment[index] + (1 - beta2) * g * g
            let mHat = state.firstMoment[index] / (1 - pow(beta1, step))
            let vHat = state.secondMoment[index] / (1 - pow(beta2, step))
            state.weights[index] -= learningRate * mHat / (sqrt(vHat) + epsilon)
        }
        state.biasFirstMoment = beta1 * state.biasFirstMoment + (1 - beta1) * gradient
        state.biasSecondMoment = beta2 * state.biasSecondMoment + (1 - beta2) * gradient * gradient
        let biasM = state.biasFirstMoment / (1 - pow(beta1, step))
        let biasV = state.biasSecondMoment / (1 - pow(beta2, step))
        state.bias -= learningRate * biasM / (sqrt(biasV) + epsilon)
    }

    private func withState(_ scope: String, _ body: (MVDAdaptiveLearningState) -> MVDAdaptiveLearningState) -> MVDAdaptiveLearningState {
        lock.lock(); defer { lock.unlock() }
        return body(readState(scope))
    }

    private func readState(_ scope: String) -> MVDAdaptiveLearningState {
        guard let data = try? Data(contentsOf: stateURL(scope: scope)),
              let state = try? JSONDecoder().decode(MVDAdaptiveLearningState.self, from: data) else { return MVDAdaptiveLearningState() }
        return state
    }

    private func writeState(_ state: MVDAdaptiveLearningState, scope: String) {
        let url = stateURL(scope: scope)
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        if let data = try? JSONEncoder().encode(state) { try? data.write(to: url, options: .atomic) }
    }

    private func rollbackURL(scope: String) -> URL { baseURL(scope: scope).appendingPathComponent("rollback_state.json") }

    private func updateManifest(scope: String, trainingId: String, match: MVDHVKMatch,
                                features: [Float], label: Float, step: Int) {
        let parts = scope.split(separator: "|", omittingEmptySubsequences: false).map(String.init)
        var manifest = (try? Data(contentsOf: manifestURL(scope: scope))).flatMap { try? JSONDecoder().decode(MVDHVKNeuralManifest.self, from: $0) }
            ?? MVDHVKNeuralManifest(customerCode: parts.first ?? "", manufacturer: parts.dropFirst().first ?? "", aircraftModel: parts.dropFirst(2).first ?? "")
        manifest.samples.append(MVDHVKNeuralSample(trainingId: trainingId,
                                                    customerCode: manifest.customerCode,
                                                    manufacturer: manifest.manufacturer,
                                                    aircraftModel: manifest.aircraftModel,
                                                    locationId: match.locationId,
                                                    documentId: match.documentIds.first ?? "",
                                                    featureVector: features,
                                                    label: label,
                                                    createdAtEpochMs: Int64(Date().timeIntervalSince1970 * 1000)))
        if manifest.samples.count > manifest.rehearsalCapacity {
            manifest.samples.removeFirst(manifest.samples.count - manifest.rehearsalCapacity)
        }
        manifest.lastStep = step
        manifest.updatedAtEpochMs = Int64(Date().timeIntervalSince1970 * 1000)
        let url = manifestURL(scope: scope)
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        if let data = try? JSONEncoder().encode(manifest) { try? data.write(to: url, options: .atomic) }
    }

    private func manifestURL(scope: String) -> URL { baseURL(scope: scope).appendingPathComponent("model_manifest.json") }

    private func readBuffer(_ scope: String) -> [MVDRehearsalSample] {
        guard let data = try? Data(contentsOf: bufferURL(scope: scope)),
              let value = try? JSONDecoder().decode([MVDRehearsalSample].self, from: data) else { return [] }
        return value
    }

    private func appendHistory(_ sample: MVDRehearsalSample, scope: String) {
        let directory = stateURL(scope: scope).deletingLastPathComponent()
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        if let data = try? JSONEncoder().encode(sample), let line = String(data: data, encoding: .utf8) {
            let history = directory.appendingPathComponent("feedback_history.jsonl")
            if let handle = try? FileHandle(forWritingTo: history) {
                handle.seekToEndOfFile()
                handle.write((line + "\n").data(using: .utf8)!)
                handle.closeFile()
            } else if let data = (line + "\n").data(using: .utf8) {
                try? data.write(to: history, options: .atomic)
            }
        }
        var buffer = readBuffer(scope)
        buffer.append(sample)
        if buffer.count > bufferLimit { buffer.removeFirst(buffer.count - bufferLimit) }
        if let data = try? JSONEncoder().encode(buffer) { try? data.write(to: bufferURL(scope: scope), options: .atomic) }
    }

    private func stateURL(scope: String) -> URL { baseURL(scope: scope).appendingPathComponent("state.json") }
    private func bufferURL(scope: String) -> URL { baseURL(scope: scope).appendingPathComponent("rehearsal_buffer.json") }
    private func baseURL(scope: String) -> URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("SmartLookApp/AdaptiveLearning", isDirectory: true)
            .appendingPathComponent(scope.replacingOccurrences(of: "/", with: "_"), isDirectory: true)
    }

    private static func features(_ scores: [MVDHVKLayer: Double]) -> [Float] {
        [.LE, .CE, .PE, .SE].map { Float(max(0, min(1, scores[$0] ?? 0))) }
    }
    private static func dot(_ lhs: [Float], _ rhs: [Float]) -> Float { zip(lhs, rhs).reduce(0) { $0 + $1.0 * $1.1 } }
    private static func relu(_ value: Float) -> Float { max(0, value) }
}

enum MVDHVKPackageError: LocalizedError {
    case incomplete([String])
    var errorDescription: String? {
        if case let .incomplete(reasons) = self { return "HVK package protected: \(reasons.joined(separator: ", "))" }
        return "HVK package rejected."
    }
}

/// Server-bound package gate. Partial LE/CE/PE/SE packages never enter the
/// trainer outbox; this prevents incomplete knowledge from reaching the hub.
enum MVDHVKPackageGuard {
    static func validate(_ payload: MVDTrainingPayload) -> [String] {
        var reasons: [String] = []
        if payload.hvkTrainingId?.isEmpty != false { reasons.append("missing trainingId") }
        if payload.sharedLocationId?.isEmpty != false { reasons.append("missing LocationID") }
        if payload.customerCode.isEmpty || payload.manufacturer.isEmpty || payload.model.isEmpty || payload.model == "N/A" {
            reasons.append("missing aircraft scope")
        }
        if payload.hvkDocuments.isEmpty { reasons.append("missing document") }
        let states = payload.hvkLayerStates ?? [:]
        for layer in MVDHVKLayer.allCases where states[layer.rawValue] != "READY" { reasons.append("\(layer.rawValue) incomplete") }
        if payload.imageEmbeddings.isEmpty { reasons.append("missing embeddings") }
        return reasons
    }
}

struct MVDTrainerOutboxPackage: Codable, Identifiable {
    var id: String { packageId }
    var schemaVersion: Int = 1
    var packageId: String
    var createdAtEpochMs: Int64
    var customer: String
    var manufacturer: String
    var model: String
    var payload: MVDTrainingPayload
}

/// Additive trainer outbox. Packages are embeddings-only and partitioned by
/// customer/manufacturer/model, so the same aircraft model never mixes neural
/// experience between clients.
enum MVDTrainerOutbox {
    static func enqueue(_ payload: MVDTrainingPayload) throws -> URL {
        let reasons = MVDHVKPackageGuard.validate(payload)
        guard reasons.isEmpty else { throw MVDHVKPackageError.incomplete(reasons) }
        let package = MVDTrainerOutboxPackage(
            packageId: payload.hvkTrainingId ?? payload.id,
            createdAtEpochMs: Int64(Date().timeIntervalSince1970 * 1000),
            customer: payload.customerCode, manufacturer: payload.manufacturer,
            model: payload.model, payload: payload
        )
        let folder = baseURL().appendingPathComponent(scope(payload), isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let url = folder.appendingPathComponent("\(package.packageId).json")
        let data = try JSONEncoder().encode(package)
        try data.write(to: url, options: .atomic)
        return url
    }

    static func pendingPackages() -> [URL] {
        let root = baseURL()
        guard let enumerator = FileManager.default.enumerator(at: root, includingPropertiesForKeys: nil) else { return [] }
        return enumerator.compactMap {
            guard let url = $0 as? URL, url.pathExtension == "json", !url.pathComponents.contains("Sent") else { return nil }
            return url
        }
    }

    static func markSent(_ url: URL) throws {
        let sent = url.deletingLastPathComponent().appendingPathComponent("Sent", isDirectory: true)
        try FileManager.default.createDirectory(at: sent, withIntermediateDirectories: true)
        let destination = sent.appendingPathComponent(url.lastPathComponent)
        try FileManager.default.copyItem(at: url, to: destination)
        try FileManager.default.removeItem(at: url)
    }

    private static func scope(_ payload: MVDTrainingPayload) -> String {
        [payload.customerCode, payload.manufacturer, payload.model]
            .map { $0.replacingOccurrences(of: "/", with: "_") }
            .joined(separator: "_")
    }

    private static func baseURL() -> URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("SmartLookApp/TrainerOutbox", isDirectory: true)
    }
}

/// Append-only local memory of accepted HVK payloads. It is intentionally
/// separate from the searchable index and survives later library updates.
enum MVDHVKMemoryStore {
    static func append(_ payload: MVDTrainingPayload) {
        guard MVDHVKPackageGuard.validate(payload).isEmpty else { return }
        let folder = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("SmartLookApp/KnowledgeMemory", isDirectory: true)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        guard let data = try? JSONEncoder().encode(payload) else { return }
        let file = folder.appendingPathComponent("\(payload.customerCode)_\(payload.manufacturer)_\(payload.model).jsonl")
        if let handle = try? FileHandle(forWritingTo: file) {
            handle.seekToEndOfFile(); handle.write(data); handle.write("\n".data(using: .utf8)!); handle.closeFile()
        } else {
            var initial = data
            initial.append("\n".data(using: .utf8)!)
            try? initial.write(to: file, options: .atomic)
        }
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
            let documentIds = payload.hvkDocuments.map(\.id)
            if documentIds.isEmpty {
                if let documentId = payload.hvkDocumentId?.nilIfEmpty { relation.documentIds.insert(documentId) }
            } else {
                relation.documentIds.formUnion(documentIds)
            }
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
            let locationEmbeddings = embeddingRecords(object["embeddings"], level: .LE)
            locations[id] = MVDHVKLocationRecord(
                locationId: id,
                locationName: string(object, "locationName") ?? string(object, "name") ?? id,
                customer: string(object, "customer") ?? "",
                manufacturer: string(object, "manufacturer") ?? "",
                model: string(object, "model") ?? "",
                vectors: uniqueVectors(vectors(object["vectors"]) + locationEmbeddings.map(\.vector)),
                sourceIds: strings(object["sourceIds"]) + locationEmbeddings.map(\.sourceId),
                embeddings: locationEmbeddings.isEmpty ? nil : locationEmbeddings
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
            vectors: uniqueVectors(vectors(object["vectors"]) + embeddingRecords(object["embeddings"], level: layer).map(\.vector)),
            sourceIds: strings(object["sourceIds"]),
            sourceRole: MVDHVKSourceRole(rawValue: (string(object, "sourceRole") ?? "").uppercased()),
            contextSourceId: string(object, "contextSourceId") ?? "",
            state: string(object, "state") ?? "READY"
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

    private func embeddingRecords(_ value: Any?, level: MVDHVKLayer) -> [MVDHVKEmbeddingRecord] {
        guard let items = value as? [[String: Any]] else { return [] }
        return items.compactMap { item in
            let vector = vectors(item["vector"]).first ?? []
            guard !vector.isEmpty else { return nil }
            return MVDHVKEmbeddingRecord(
                level: MVDHVKLayer(rawValue: (string(item, "level") ?? level.rawValue).uppercased()) ?? level,
                vector: vector,
                modelId: string(item, "modelId") ?? "",
                sourceId: string(item, "sourceId") ?? "",
                sourceRole: MVDHVKSourceRole(rawValue: (string(item, "sourceRole") ?? "").uppercased()),
                contextSourceId: string(item, "contextSourceId") ?? "",
                state: string(item, "state") ?? "READY",
                createdAtEpochMs: (item["createdAtEpochMs"] as? NSNumber)?.int64Value ?? 0
            )
        }
    }

    private func vectors(_ value: Any?) -> [[Float]] {
        if let nested = value as? [[Any]] { return nested.map { $0.compactMap { ($0 as? NSNumber)?.floatValue } }.filter { !$0.isEmpty } }
        if let flat = value as? [Any] { return [flat.compactMap { ($0 as? NSNumber)?.floatValue }].filter { !$0.isEmpty } }
        return []
    }

    private func uniqueVectors(_ values: [[Float]]) -> [[Float]] {
        var seen = Set<String>()
        return values.filter { vector in
            let key = vector.map { String($0) }.joined(separator: ",")
            return !key.isEmpty && seen.insert(key).inserted
        }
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
                    "sourceIds": imageFiles,
                    "embeddings": embeddingDictionaries(vectors, level: .LE,
                                                         sourceIds: imageFiles,
                                                         sourceRole: .leReference)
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
                "contextLocationId": payload.hvkContextLocationId ?? "",
                "contextLocationName": payload.hvkContextLocationName ?? "",
                "sourceRole": layer == .LE ? MVDHVKSourceRole.leReference.rawValue : (layer == .PE ? MVDHVKSourceRole.peTarget.rawValue : MVDHVKSourceRole.context.rawValue),
                "contextSourceId": layer == .PE ? (payload.hvkContextLocationId ?? "") : "",
                "state": "READY",
                "vectors": vectors,
                "sourceIds": imageFiles,
                "embeddings": embeddingDictionaries(vectors, level: layer,
                                                     sourceIds: imageFiles,
                                                     sourceRole: layer == .LE ? .leReference : (layer == .PE ? .peTarget : .context)),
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
        if layer == .CE && enriched.hvkContextLocationId == nil {
            enriched.hvkContextLocationId = location.id
            enriched.hvkContextLocationName = payload.hvkContextLocationName?.nilIfEmpty ?? location.name
        }
        var states = enriched.hvkLayerStates ?? [:]
        states[layer.rawValue] = "READY"
        if states["SE"] == nil { states["SE"] = "PENDING" }
        enriched.hvkLayerStates = states
        enriched.hvkDocuments = documents
        var records = enriched.hvkEmbeddings ?? []
        records.append(contentsOf: vectors.map { MVDHVKEmbeddingRecord(
            level: layer, vector: $0, modelId: "mobilenetv2_embedding",
            sourceId: imageFiles.first ?? "", sourceRole: layer == .LE ? .leReference : (layer == .PE ? .peTarget : .context),
            contextSourceId: layer == .PE ? (payload.hvkContextLocationId ?? "") : "",
            state: "READY", createdAtEpochMs: Int64(Date().timeIntervalSince1970 * 1000)
        ) })
        enriched.hvkEmbeddings = records
        enriched.imageEmbeddings = vectors
        enriched.hvkKnowledgeGraph = loadKnowledgeGraph(root: root)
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
            "locationId": location.id, "vectors": [vector], "sourceIds": ["SEMANTIC"],
            "sourceRole": MVDHVKSourceRole.context.rawValue, "state": "READY",
            "embeddings": embeddingDictionaries([vector], level: .SE,
                                                 sourceIds: ["SEMANTIC"],
                                                 sourceRole: .context),
            "documentIds": documents.map(\.id)
        ])
        var enriched = payload
        enriched.hvkSemanticFingerprint = SHA256Fingerprint.make(text)
        enriched.hvkSemanticEmbedding = vector
        var records = enriched.hvkEmbeddings ?? []
        records.append(MVDHVKEmbeddingRecord(level: .SE, vector: vector,
                                              modelId: "local-semantic-hash",
                                              sourceId: "SEMANTIC", sourceRole: .context,
                                              contextSourceId: location.id, state: "READY",
                                              createdAtEpochMs: Int64(Date().timeIntervalSince1970 * 1000)))
        enriched.hvkEmbeddings = records
        var states = enriched.hvkLayerStates ?? [:]
        states["SE"] = "READY"
        enriched.hvkLayerStates = states
        enriched.hvkKnowledgeGraph = loadKnowledgeGraph(root: root)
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
            } else if key == "embeddings" {
                let old = object[key] as? [[String: Any]] ?? []
                let added = value as? [[String: Any]] ?? []
                let signatures = Set(old.compactMap { embeddingSignature($0) })
                object[key] = old + added.filter { !signatures.contains(embeddingSignature($0) ?? "") }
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

    private static func embeddingDictionaries(_ vectors: [[Float]], level: MVDHVKLayer,
                                              sourceIds: [String], sourceRole: MVDHVKSourceRole) -> [[String: Any]] {
        vectors.enumerated().map { index, vector in
            ["level": level.rawValue, "vector": vector,
             "modelId": "mobilenetv2_embedding",
             "sourceId": sourceIds.indices.contains(index) ? sourceIds[index] : "",
             "sourceRole": sourceRole.rawValue, "state": "READY",
             "createdAtEpochMs": Int64(Date().timeIntervalSince1970 * 1000)]
        }
    }

    private static func embeddingSignature(_ object: [String: Any]) -> String? {
        guard let level = object["level"] as? String,
              let sourceId = object["sourceId"] as? String else { return nil }
        return "\(level)|\(sourceId)|\(object["vector"] as? [NSNumber] ?? [])"
    }

    private static func loadKnowledgeGraph(root: URL) -> MVDHVKEngineeringGraph? {
        let url = root.appendingPathComponent("_HVK/KnowledgeGraph/engineering_graph.json")
        guard let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode(MVDHVKEngineeringGraph.self, from: data)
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
        relations.append(["id": "training:\(trainingId):location:\(location.id)", "from": "training:\(trainingId)", "to": "location:\(location.id)", "type": "AT_LOCATION", "confidence": 1.0, "isBidirectional": true])
        for document in documents {
            relations.append(["id": "training:\(trainingId):document:\(document.id)", "from": "training:\(trainingId)", "to": "document:\(document.id)", "type": "USES_DOCUMENT", "confidence": 1.0, "isBidirectional": true])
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
