import Foundation
import Combine
import NaturalLanguage

/// Local-only store. Real AA resources are imported later into Application Support;
/// this fixture is intentionally sanitized and contains no aircraft data.
final class MVDLocalStore: ObservableObject {
    @Published private(set) var training: [MVDTrainingPayload] = [
        MVDTrainingPayload(aircraftNose: "7LA", model: "B777-300", customerCode: "DEMO", manualType: "AMM", ataChapter: "33-42", partName: "Sanitized light assembly", faultCode: "33-42-00", eicasMessage: "DEMO LIGHT", pinpointLink: "https://example.com/sanitized-boeing-link", description: "Sanitized MVD fixture for local search validation")
    ]

    @Published private(set) var audit: [MVDAuditItem] = [
        MVDAuditItem(id: "DEMO-33-42-001", ucid: "33-42-001", title: "Sanitized light assembly", isDone: false, boeingLink: "https://example.com/sanitized-boeing-link", manualRef: "AMM 33-42", imageFiles: [], originClient: "DEMO"),
        MVDAuditItem(id: "DEMO-22-31-002", ucid: "22-31-002", title: "Sanitized valve reference", isDone: true, boeingLink: "https://example.com/sanitized-boeing-link", manualRef: "AMM 22-31", imageFiles: [], originClient: "DEMO")
    ]

    @Published private(set) var lastSearchEmbedding: [Double] = []
    @Published private(set) var searchFeedback: [String: Bool] = [:]

    init() {
        loadPrivateTrainingIndex()
    }

    /// Reads only files already present on the iPad. Nothing is uploaded and the
    /// directory structure remains the Android-compatible search hierarchy.
    func loadPrivateTrainingIndex() {
        var imported: [MVDTrainingPayload] = []
        let roots = [
            FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
                .appendingPathComponent("TrainingData", isDirectory: true),
            FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
                .appendingPathComponent("TrainingData", isDirectory: true)
        ]
        for root in roots {
            guard let enumerator = FileManager.default.enumerator(at: root, includingPropertiesForKeys: [.isRegularFileKey]) else { continue }
            for case let url as URL in enumerator where url.pathExtension.lowercased() == "json" {
                guard let data = try? Data(contentsOf: url) else { continue }
                if let values = try? JSONDecoder().decode([MVDTrainingPayload].self, from: data) {
                    imported.append(contentsOf: values)
                } else if let value = try? JSONDecoder().decode(MVDTrainingPayload.self, from: data) {
                    imported.append(value)
                } else if let value = try? JSONDecoder().decode(MVDAndroidTrainingRecord.self, from: data) {
                    imported.append(value.asPayload(manualType: url.deletingLastPathComponent().lastPathComponent))
                }
            }
        }
        let importedIDs = Set(imported.map(\.id))
        training.removeAll { importedIDs.contains($0.id) }
        training.append(contentsOf: imported)
    }

    func search(eicas: String, fim: String, maint: String, manual: String) -> [MVDTrainingPayload] {
        let e = eicas.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let f = fim.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let m = maint.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return training.filter { item in
            manual.isEmpty || item.manualType.caseInsensitiveCompare(manual) == .orderedSame
        }.filter { item in
            e.isEmpty && f.isEmpty && m.isEmpty || relevance(of: item, eicas: e, fim: f, maint: m) > 0
        }.sorted { relevance(of: $0, eicas: e, fim: f, maint: m) > relevance(of: $1, eicas: e, fim: f, maint: m) }
    }

    func registerSearchFeedback(for payload: MVDTrainingPayload, positive: Bool) {
        let fields = [payload.eicasMessage, payload.faultCode, payload.matMessage,
                      payload.partName, payload.ataChapter, payload.description]
        lastSearchEmbedding = MVDLocalEmbedding.vector(for: fields.joined(separator: " "))
        searchFeedback[payload.id] = positive
        let folder = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("SearchFeedback", isDirectory: true)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let record: [String: Any] = ["recordId": payload.id, "positive": positive,
                                     "embedding": lastSearchEmbedding]
        if let data = try? JSONSerialization.data(withJSONObject: record) {
            try? data.write(to: folder.appendingPathComponent("\(payload.id).json"), options: .atomic)
        }
    }

    private func relevance(of item: MVDTrainingPayload, eicas: String, fim: String, maint: String) -> Int {
        let fields = [
            item.eicasMessage.lowercased(), item.faultCode.lowercased(), item.matMessage.lowercased(),
            item.partName.lowercased(), item.ataChapter.lowercased(), item.description.lowercased()
        ]
        let queries = [eicas, fim, maint].filter { !$0.isEmpty }
        guard !queries.isEmpty else { return 1 }
        let lexicalScore = queries.reduce(0) { total, query in
            total + (fields.contains { $0.contains(query) } ? 1 : 0)
        }
        let itemVector = MVDLocalEmbedding.vector(for: fields.joined(separator: " "))
        let queryVector = MVDLocalEmbedding.vector(for: queries.joined(separator: " "))
        let localSimilarity = Int(MVDLocalEmbedding.cosine(itemVector, queryVector) * 10)
        return lexicalScore * 10 + localSimilarity
    }

    func toggleAudit(id: String) {
        guard let index = audit.firstIndex(where: { $0.id == id }) else { return }
        audit[index].isDone.toggle()
    }

    func saveTraining(_ payload: MVDTrainingPayload) {
        training.removeAll { $0.id == payload.id }
        training.append(payload)
        let folder = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("TrainingData", isDirectory: true)
            .appendingPathComponent(payload.aircraftNose, isDirectory: true)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        if let data = try? JSONEncoder().encode(training) {
            try? data.write(to: folder.appendingPathComponent("training-index.json"), options: .atomic)
        }
    }
}

/// Local compatibility adapter for the Android TrainingPayload JSON shape.
/// Every property is optional so older Android records remain readable when a
/// field was introduced in a later version.
private struct MVDAndroidTrainingRecord: Decodable {
    let ucid: String?
    let recordId: String?
    let customerCode: String?
    let employeeId: String?
    let aircraftNose: String?
    let model: String?
    let partName: String?
    let ataChapter: String?
    let subAta: String?
    let unit: String?
    let item: String?
    let faultCode: String?
    let matMessage: String?
    let eicasMessage: String?
    let eicasLevel: String?
    let pinpointLink: String?
    let trainingProcedureLink: String?
    let pageNumber: String?
    let isRii: Bool?
    let isLmp: Bool?
    let isEtops: Bool?
    let isAadr: Bool?
    let isGpm: Bool?
    let isEo: Bool?
    let checkLink: String?
    let description: String?
    let imageFiles: [String]?
    let labeledName: String?

    func asPayload(manualType: String) -> MVDTrainingPayload {
        var result = MVDTrainingPayload()
        result.recordId = recordId ?? ucid ?? UUID().uuidString
        result.aircraftNose = aircraftNose ?? "N/A"
        result.model = model ?? "N/A"
        result.customerCode = customerCode ?? "DEMO"
        result.manualType = manualType.uppercased()
        result.ataChapter = ataChapter ?? "N/A"
        result.subAta = subAta ?? ""
        result.partName = partName ?? labeledName ?? "Imported component"
        result.faultCode = faultCode ?? ""
        result.matMessage = matMessage ?? ""
        result.eicasMessage = eicasMessage ?? ""
        result.eicasLevel = eicasLevel ?? ""
        result.pinpointLink = pinpointLink ?? ""
        result.trainingProcedureLink = trainingProcedureLink ?? ""
        result.pageNumber = pageNumber ?? ""
        result.isRii = isRii ?? false
        result.isLmp = isLmp ?? false
        result.isEtops = isEtops ?? false
        result.isAadr = isAadr ?? false
        result.isGpm = isGpm ?? false
        result.isEo = isEo ?? false
        result.checkLink = checkLink ?? ""
        result.description = description ?? ""
        result.imageFiles = imageFiles ?? []
        return result
    }
}

/// Small offline vector fingerprint used until a Core ML embedding model is added.
/// It is deterministic, has no network dependency, and is safe for sanitized MVD data.
private enum MVDLocalEmbedding {
    static let dimensions = 32
    private static let systemEnglishEmbedding = NLEmbedding.sentenceEmbedding(for: .english)

    static func vector(for text: String) -> [Double] {
        if let vector = systemEnglishEmbedding?.vector(for: text), !vector.isEmpty {
            return vector
        }
        return fallbackVector(for: text)
    }

    private static func fallbackVector(for text: String) -> [Double] {
        var result = Array(repeating: 0.0, count: dimensions)
        let tokens = text.lowercased().split { !$0.isLetter && !$0.isNumber }
        for token in tokens {
            var hash = 5381
            for scalar in token.unicodeScalars { hash = ((hash << 5) &+ hash) &+ Int(scalar.value) }
            let index = abs(hash) % dimensions
            result[index] += 1.0
        }
        return result
    }

    static func cosine(_ lhs: [Double], _ rhs: [Double]) -> Double {
        let dot = zip(lhs, rhs).reduce(0) { $0 + ($1.0 * $1.1) }
        let left = sqrt(lhs.reduce(0) { $0 + ($1 * $1) })
        let right = sqrt(rhs.reduce(0) { $0 + ($1 * $1) })
        guard left > 0, right > 0 else { return 0 }
        return dot / (left * right)
    }
}
