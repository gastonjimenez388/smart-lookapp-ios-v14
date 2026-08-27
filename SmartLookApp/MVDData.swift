import Foundation

struct MVDEditTrainingContext: Codable, Hashable {
    var editMode: Bool = false
    var originalClient: String = ""
    var originalUCID: String = ""
    var originalRecordId: String = ""
    var manufacturer: String = ""
    var model: String = ""
}

/// Local fleet manifest. The shipped values are sanitized demo entries; a private
/// manifest can be imported later into Application Support without GitHub access.
struct MVDPrivateFleetManifest: Codable {
    var aircraft: [MVDFleetAircraft]
}

struct MVDFleetAircraft: Codable, Identifiable, Hashable {
    var id: String { "\(customer)-\(nose)" }
    let nose: String
    let model: String
    let customer: String
}

enum MVDLocalFleetCatalog {
    static let demo: [MVDFleetAircraft] = [
        .init(nose: "7LA", model: "B777-300", customer: "AA"),
        .init(nose: "7LB", model: "B777-300", customer: "AA"),
        .init(nose: "7AA", model: "B777-200", customer: "AA"),
        .init(nose: "7AD", model: "B777-200", customer: "AA"),
        .init(nose: "2001", model: "B777-200", customer: "UA")
    ]

    static func load() -> [MVDFleetAircraft] {
        let url = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("PrivateFleet", isDirectory: true)
            .appendingPathComponent("fleet-manifest.json")
        guard let data = try? Data(contentsOf: url),
              let manifest = try? JSONDecoder().decode(MVDPrivateFleetManifest.self, from: data),
              !manifest.aircraft.isEmpty else { return demo }
        return manifest.aircraft.sorted { $0.nose.localizedStandardCompare($1.nose) == .orderedAscending }
    }
}

struct MVDPrivateSeatManifest: Codable {
    var nose: String
    var seats: [String]
}

enum MVDLocalSeatCatalog {
    static func seats(for nose: String) -> [String] {
        let root = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("PrivateFleet", isDirectory: true)
        if let files = try? FileManager.default.contentsOfDirectory(at: root, includingPropertiesForKeys: nil),
           let url = files.first(where: { $0.lastPathComponent == "seat-\(nose.uppercased()).json" }),
           let data = try? Data(contentsOf: url),
           let manifest = try? JSONDecoder().decode(MVDPrivateSeatManifest.self, from: data) {
            return manifest.seats.sorted { $0.localizedStandardCompare($1) == .orderedAscending }
        }
        return []
    }
}

/// Mirrors the Android TrainingPayload without embedding operational data.
struct MVDTrainingPayload: Codable, Identifiable {
    var id: String { recordId.isEmpty ? "\(aircraftNose)-\(ataChapter)-\(partName)" : recordId }
    var recordId: String = ""
    var aircraftNose: String = "N/A"
    var model: String = "N/A"
    var customerCode: String = "DEMO"
    var manualType: String = "AMM"
    var ataChapter: String = "N/A"
    var subAta: String = ""
    var unit: String = ""
    var item: String = ""
    var partName: String = "Sanitized component"
    var faultCode: String = ""
    var matMessage: String = ""
    var eicasMessage: String = ""
    var eicasLevel: String = ""
    var pinpointLink: String = ""
    var trainingProcedureLink: String = ""
    var pageNumber: String = ""
    var isRii: Bool = false
    var riiLink: String = ""
    var isLmp: Bool = false
    var lmpLink: String = ""
    var isEtops: Bool = false
    var isGpm: Bool = false
    var etopsLink: String = ""
    var isEo: Bool = false
    var checkLink: String = ""
    var isEo: Bool = false
    var eoLink: String = ""
    var isAadr: Bool = false
    var aadrLink: String = ""
    var description: String = "No description available"
    var imageFiles: [String] = []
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

enum MVDAuthRole: String, Codable {
    case admin = "ADMIN"
    case moc = "MOC"
    case manager = "MANAGER"
    case trainer = "TRAINER"
    case mechanic = "MECH"
}

struct MVDAuthResult {
    let role: MVDAuthRole
    let firstName: String
}

/// Demo-only authentication mirror. Production credentials must stay local/private.
enum MVDLocalAuth {
    static func authenticate(employeeID: String, password: String) -> MVDAuthResult? {
        let id = employeeID.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let pass = password.trimmingCharacters(in: .whitespacesAndNewlines)
        switch (id, pass) {
        case ("admin@smartlookapp.com", "admin123"): return MVDAuthResult(role: .admin, firstName: "Admin")
        case ("224170", "moc1"): return MVDAuthResult(role: .moc, firstName: "Dave")
        case ("224160", "manager1"): return MVDAuthResult(role: .manager, firstName: "Adrian")
        case ("trainer1", "trainer1"): return MVDAuthResult(role: .trainer, firstName: "Gaston")
        case ("trainer2", "trainer2"): return MVDAuthResult(role: .trainer, firstName: "Jon")
        case ("224150", "user1"): return MVDAuthResult(role: .mechanic, firstName: "Gaston")
        case ("224140", "user2"): return MVDAuthResult(role: .mechanic, firstName: "Mechanic")
        default: return nil
        }
    }
}

enum MVDAircraftConfigurationType: String, Codable {
    case group1 = "GROUP_1"
    case group2 = "GROUP_2"
    case preOlympus = "PRE_OLYMPUS"
    case postOlympus = "POST_OLYMPUS"
    case unknown = "UNKNOWN"
}

struct MVDAircraftCabinConfiguration: Codable, Identifiable {
    let id = UUID()
    let aircraftModel: String
    let customerCode: String
    let configurationType: MVDAircraftConfigurationType
    let configurationName: String
    let noseIDs: Set<String>
    let firstClassSeats: Int
    let businessClassSeats: Int
    let flightAttendantStations: Int
    let flightDeckStations: Int
}

/// Configuration authority: aircraft identity comes from the fleet, then the cabin type is resolved.
enum MVDAircraftConfiguration {
    static let demo7AD = MVDAircraftCabinConfiguration(
        aircraftModel: "B777-200",
        customerCode: "DEMO",
        configurationType: .unknown,
        configurationName: "Local MVD configuration pending verified import",
        noseIDs: ["7AD"],
        firstClassSeats: 0,
        businessClassSeats: 0,
        flightAttendantStations: 8,
        flightDeckStations: 2
    )

    static func findByNose(_ nose: String) -> MVDAircraftCabinConfiguration? {
        demo7AD.noseIDs.contains(nose.uppercased()) ? demo7AD : nil
    }
}

enum MVDCMMComponentType: String, Codable {
    case firstClassSuite = "FIRST_CLASS_SUITE"
    case businessClassSuite = "BUSINESS_CLASS_SUITE"
    case businessClassShell = "BUSINESS_CLASS_SHELL"
    case seatRestraint = "SEAT_RESTRAINT"
    case seatBelt = "SEAT_BELT"
    case flightAttendantSeat = "FLIGHT_ATTENDANT_SEAT"
}

struct MVDCMMDocument: Codable, Identifiable {
    let id = UUID()
    let cmmNumber: String
    var filename: String { "cmm\(cmmNumber.lowercased())" }
    var displayName: String { "CMM \(cmmNumber)" }
}

struct MVDCMMApplicabilityContext: Codable {
    let manufacturer: String
    let aircraftModel: String
    let nose: String
    let configurationType: MVDAircraftConfigurationType?
    let componentType: MVDCMMComponentType
    let location: MVDCMMLocationSelection?
}

struct MVDCMMRoutingResult: Codable {
    let document: MVDCMMDocument
    let aircraftModel: String
    let nose: String
    let trainingFolder: String
}

/// Central CMM router. It intentionally returns nil until a verified private seat/CMM map is imported.
enum MVDCMMApplicability {
    static func resolve(_ context: MVDCMMApplicabilityContext) -> MVDCMMRoutingResult? {
        guard context.manufacturer.caseInsensitiveCompare("Boeing") == .orderedSame,
              MVDAircraftConfiguration.findByNose(context.nose) != nil else { return nil }
        return nil
    }

    static func buildTrainingFolder(document: MVDCMMDocument, customerCode: String = "DEMO") -> String {
        "Application Support/TrainingData/\(customerCode)/Boeing/CMM/\(document.filename)"
    }
}

enum MVDCMMLocationDomain: String, Codable {
    case none = "NONE"
    case seat = "SEAT"
    case galley = "GALLEY"
    case lavatory = "LAVATORY"
    case flightDeck = "FLIGHT_DECK"
    case attendantStation = "ATTENDANT_STATION"
    case stowageBin = "STOWAGE_BIN"
    case emergencyEquipment = "EMERGENCY_EQUIPMENT"
}

struct MVDCMMLocationSelection: Codable {
    let domain: MVDCMMLocationDomain
    let location: String
}

struct MVDSeatMapEntry: Codable, Identifiable {
    let id = UUID()
    let fromRow: Int
    let toRow: Int
    let positions: Set<String>
    let cabinClass: String
    let cmmNumber: String?

    func contains(seat: String) -> Bool {
        let normalized = seat.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        let digits = normalized.prefix { $0.isNumber }
        let column = String(normalized.drop { $0.isNumber })
        guard let row = Int(digits), !column.isEmpty else { return false }
        return row >= fromRow && row <= toRow && positions.contains(column)
    }
}

struct MVDLocationConfiguration: Codable, Identifiable {
    let id = UUID()
    let manufacturer: String
    let aircraftModel: String
    let nose: String
    let seats: [MVDSeatMapEntry]
    let attendantStations: [String]
}

/// Resolver boundary for private local configuration files. No positions are invented here.
enum MVDLocationData {
    static func configuration(manufacturer: String, model: String, nose: String) -> MVDLocationConfiguration? {
        guard manufacturer.caseInsensitiveCompare("Boeing") == .orderedSame,
              model.replacingOccurrences(of: " ", with: "-").caseInsensitiveCompare("B777-200") == .orderedSame,
              nose.uppercased() == "7AD" else { return nil }
        return MVDLocationConfiguration(manufacturer: "Boeing", aircraftModel: "B777-200", nose: "7AD", seats: [], attendantStations: ["L1", "R1", "L2", "R2", "L3", "R3", "L4", "R4"])
    }

    static func resolveCMM(for selection: MVDCMMLocationSelection, configuration: MVDLocationConfiguration) -> String? {
        guard selection.domain == .seat else { return nil }
        return configuration.seats.first { $0.contains(seat: selection.location) }?.cmmNumber
    }
}
