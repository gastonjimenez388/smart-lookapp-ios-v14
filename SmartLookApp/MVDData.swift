import Foundation

/// Mirrors the Android TrainingPayload without embedding operational data.
struct MVDTrainingPayload: Codable, Identifiable {
    var id: String { "\(aircraftNose)-\(ataChapter)-\(partName)" }
    var aircraftNose: String = "N/A"
    var model: String = "N/A"
    var customerCode: String = "DEMO"
    var manualType: String = "AMM"
    var ataChapter: String = "N/A"
    var partName: String = "Sanitized component"
    var faultCode: String = ""
    var matMessage: String = ""
    var eicasMessage: String = ""
    var pinpointLink: String = ""
    var trainingProcedureLink: String = ""
    var isRii: Bool = false
    var riiLink: String = ""
    var isLmp: Bool = false
    var lmpLink: String = ""
    var isEtops: Bool = false
    var etopsLink: String = ""
    var isEo: Bool = false
    var eoLink: String = ""
    var isAadr: Bool = false
    var aadrLink: String = ""
    var description: String = "No description available"
    var imageFiles: [String] = []
    // Location/CMM metadata selected from the shared CMM Location overlay.
    var locationDomain: String = ""
    var componentLocation: String = ""
    var cmmNumbers: [String] = []
}

struct MVDTrainingLink: Codable, Identifiable {
    let id = UUID()
    var manualType: String
    var ata: String
    var subAta: String
    var url: String
}

struct MVDAuditItem: Codable, Identifiable {
    let id: String
    var ucid: String
    var title: String
    var isDone: Bool
    var boeingLink: String
    var manualRef: String
    var imageFiles: [String]
    var originClient: String
}
