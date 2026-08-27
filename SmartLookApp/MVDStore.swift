import Foundation
import Combine

/// Local-only store. Real AA resources are imported later into Application Support;
/// this fixture is intentionally sanitized and contains no aircraft data.
final class MVDLocalStore: ObservableObject {
    @Published private(set) var training: [MVDTrainingPayload] = [
        MVDTrainingPayload(aircraftNose: "7LA", model: "B777-300", customerCode: "DEMO", manualType: "AMM", ataChapter: "33-42", partName: "Sanitized light assembly", faultCode: "33-42-00", eicasMessage: "DEMO LIGHT", description: "Sanitized MVD fixture for local search validation")
    ]

    @Published private(set) var audit: [MVDAuditItem] = [
        MVDAuditItem(id: "DEMO-33-42-001", ucid: "33-42-001", title: "Sanitized light assembly", isDone: false, boeingLink: "https://example.com/sanitized-boeing-link", manualRef: "AMM 33-42", imageFiles: [], originClient: "DEMO"),
        MVDAuditItem(id: "DEMO-22-31-002", ucid: "22-31-002", title: "Sanitized valve reference", isDone: true, boeingLink: "https://example.com/sanitized-boeing-link", manualRef: "AMM 22-31", imageFiles: [], originClient: "DEMO")
    ]

    func search(eicas: String, fim: String, maint: String, manual: String) -> [MVDTrainingPayload] {
        let e = eicas.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let f = fim.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let m = maint.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return training.filter { item in
            let manualMatch = manual.isEmpty || item.manualType.caseInsensitiveCompare(manual) == .orderedSame
            let text = [item.eicasMessage, item.faultCode, item.matMessage, item.partName].joined(separator: " ").lowercased()
            return manualMatch && (e.isEmpty && f.isEmpty && m.isEmpty || (!e.isEmpty && text.contains(e)) || (!f.isEmpty && text.contains(f)) || (!m.isEmpty && text.contains(m)))
        }
    }

    func toggleAudit(id: String) {
        guard let index = audit.firstIndex(where: { $0.id == id }) else { return }
        audit[index].isDone.toggle()
    }
}
