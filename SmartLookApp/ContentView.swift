import SwiftUI
import PhotosUI
import Foundation
import UIKit
import Vision
import ImageIO
import AVFoundation
import CoreImage

// MARK: - Sanitized MVD session

typealias MVDSampleAircraft = MVDFleetAircraft

private var sampleFleet: [MVDSampleAircraft] { MVDLocalFleetCatalog.load() }

struct MVDSession {
    var employeeID = "224170"
    var station = "CLT"
    var role = "MOC"
    var nose = "7LA"
    var aircraft: MVDSampleAircraft? { sampleFleet.first { $0.nose == nose } }
}

private struct MVDLogo: View {
    private var logoImage: UIImage? {
        guard let url = Bundle.main.url(forResource: "SmartLookAppLogo", withExtension: "png") else { return nil }
        return UIImage(contentsOfFile: url.path)
    }

    var body: some View {
        Group {
            if let logoImage {
                Image(uiImage: logoImage)
                    .resizable()
                    .scaledToFit()
            } else {
                Image(systemName: "airplane.circle.fill")
                    .resizable()
                    .scaledToFit()
                    .foregroundStyle(.blue)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 14))
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(.white.opacity(0.18)))
    }
}

struct ContentView: View {
    @State private var session: MVDSession?

    var body: some View {
        Group {
            if let session {
                MainShell(session: session)
            } else {
                LoginView { session = $0 }
            }
        }
        .preferredColorScheme(.dark)
    }
}

// MARK: - Login

struct LoginView: View {
    let onLogin: (MVDSession) -> Void
    @State private var employeeID = ""
    @State private var nose = ""
    @State private var station = ""
    @State private var password = ""
    @State private var error: String?

    private let stations = ["CLT", "DFW", "EZE", "GIG", "GRU", "JFK", "LHR", "MIA", "PHI", "SCL"]

    var body: some View {
        ScrollView {
            VStack(spacing: 18) {
                MVDLogo()
                    .frame(width: 170, height: 170)
                    .padding(.top, 18)

                Text("Smart Lookapp")
                    .font(.system(size: 30, weight: .heavy))
                Text("AI-POWERED FLEET MAINTENANCE")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(.blue)

                VStack(alignment: .leading, spacing: 14) {
                    Label("ACCESS CONTROL", systemImage: "person.badge.key.fill")
                        .font(.headline.weight(.bold))

                    TextField("Employee ID", text: $employeeID)
                        .textFieldStyle(.roundedBorder)
                        .textInputAutocapitalization(.never)

                    TextField("Nose Number", text: $nose)
                        .textFieldStyle(.roundedBorder)
                        .textInputAutocapitalization(.characters)

                    Picker("Station", selection: $station) {
                        Text("Select station").tag("")
                        ForEach(stations, id: \.self) { Text($0).tag($0) }
                    }
                    .pickerStyle(.menu)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(10)
                    .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 8))

                    SecureField("Password", text: $password)
                        .textFieldStyle(.roundedBorder)

                    if let error {
                        Text(error)
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(.red)
                    }

                    Button("LOGIN") {
                        let cleanNose = nose.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
                        guard !employeeID.isEmpty, !cleanNose.isEmpty, !station.isEmpty, !password.isEmpty else {
                            error = "Complete Employee ID, Nose Number, Station and Password."
                            return
                        }
                        guard let auth = MVDLocalAuth.authenticate(employeeID: employeeID, password: password) else {
                            error = "Authentication failed for this MVD demo account."
                            return
                        }
                        guard sampleFleet.contains(where: { $0.nose == cleanNose }) else {
                            error = "Nose not found in the local MVD fleet."
                            return
                        }
                        onLogin(MVDSession(employeeID: employeeID.trimmingCharacters(in: .whitespacesAndNewlines), station: station, role: auth.role.rawValue, nose: cleanNose))
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
                    .frame(maxWidth: .infinity)
                }
                .padding(20)
                .background(Color(red: 0.09, green: 0.11, blue: 0.15), in: RoundedRectangle(cornerRadius: 16))
                .overlay(RoundedRectangle(cornerRadius: 16).stroke(.white.opacity(0.08)))
            }
            .padding(22)
        }
        .background(MVDTheme.background.ignoresSafeArea())
    }
}

// MARK: - Header and navigation shell

struct MainShell: View {
    @State var session: MVDSession
    @StateObject private var store = MVDLocalStore()
    @State private var selectedTab = 0
    @State private var showFleet = false

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                AppHeader(session: session) { showFleet = true }
                TabView(selection: $selectedTab) {
                    DashboardView(session: session, selectedTab: $selectedTab)
                        .tabItem { Label("Dashboard", systemImage: "square.grid.2x2.fill") }
                        .tag(0)
                    SearchView(session: session, store: store)
                        .tabItem { Label("Search", systemImage: "magnifyingglass") }
                        .tag(1)
                    TrainingView(session: session, store: store)
                        .tabItem { Label("Training", systemImage: "brain.head.profile") }
                        .tag(2)
                    AuditView(session: session, store: store)
                        .tabItem { Label("Audit", systemImage: "checklist") }
                        .tag(3)
                }
            }
            .background(MVDTheme.background.ignoresSafeArea())
            .sheet(isPresented: $showFleet) {
                FleetSelector(session: session) { chosen in
                    session.nose = chosen.nose
                    showFleet = false
                }
                .presentationDetents([.medium, .large])
            }
        }
    }
}

struct AppHeader: View {
    let session: MVDSession
    let onFleet: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text("SMART LOOKAPP").font(.system(size: 14, weight: .black))
                    Text(session.role).font(.system(size: 9, weight: .bold)).padding(.horizontal, 5).padding(.vertical, 3)
                        .background(.red, in: RoundedRectangle(cornerRadius: 4))
                }
                Text("AERONEXARES MAINTENANCE SYSTEMS")
                    .font(.system(size: 8, weight: .bold)).foregroundStyle(.secondary)
                HStack(spacing: 10) {
                    Label(session.employeeID, systemImage: "person.circle").font(.system(size: 10, weight: .bold))
                    Label(session.station, systemImage: "location.fill").font(.system(size: 10, weight: .bold))
                }
                .foregroundStyle(.secondary)
                Text("\(session.aircraft?.model ?? "N/A") • \(session.aircraft?.customer ?? "DEMO")")
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Button(action: onFleet) {
                VStack(spacing: 2) {
                    Text(session.nose).font(.system(size: 21, weight: .black)).foregroundStyle(.blue)
                    Text("FLEET ▾").font(.system(size: 9, weight: .black)).foregroundStyle(.white)
                }
                .padding(.horizontal, 10).padding(.vertical, 6)
                .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 8))
                .overlay(RoundedRectangle(cornerRadius: 8).stroke(.blue.opacity(0.5)))
            }
        }
        .padding(.horizontal, 14).padding(.vertical, 8)
        .background(MVDTheme.background)
    }
}

struct FleetSelector: View {
    let session: MVDSession
    let onSelect: (MVDSampleAircraft) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""

    var filtered: [MVDSampleAircraft] { sampleFleet.filter { query.isEmpty || $0.nose.localizedCaseInsensitiveContains(query) || $0.model.localizedCaseInsensitiveContains(query) } }

    var body: some View {
        NavigationStack {
            List(filtered) { aircraft in
                Button { onSelect(aircraft) } label: {
                    HStack {
                        Text(aircraft.nose).font(.headline).foregroundStyle(.blue)
                        VStack(alignment: .leading) { Text(aircraft.model); Text(aircraft.customer).font(.caption).foregroundStyle(.secondary) }
                        Spacer()
                        if aircraft.nose == session.nose { Image(systemName: "checkmark.circle.fill").foregroundStyle(.green) }
                    }
                }
            }
            .searchable(text: $query, prompt: "Search Nose (UA, DL, AF, LH, AA)...")
            .navigationTitle("AIRCRAFT SELECTOR")
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } } }
        }
    }
}

// MARK: - Dashboard

struct DashboardView: View {
    let session: MVDSession
    @Binding var selectedTab: Int

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text("AI ENGINE STATUS").sectionTitle()
                HStack {
                    Label("LOCAL / READY", systemImage: "checkmark.shield.fill").foregroundStyle(.green)
                    Spacer()
                    Text("Sanitized MVD").font(.caption).foregroundStyle(.secondary)
                }
                .card()

                Text("CORE OPERATIONS").sectionTitle()
                ActionButton(title: "AI Training", icon: "brain.head.profile", color: .blue) { selectedTab = 2 }
                ActionButton(title: "Visual Intelligence Search", icon: "camera.viewfinder", color: .blue) { selectedTab = 1 }
                ActionButton(title: "Audit Checklist", icon: "checklist", color: .purple) { selectedTab = 3 }

                Text("MANAGEMENT & ANALYTICS").sectionTitle()
                ActionButton(title: "MOC Control Panel", icon: "antenna.radiowaves.left.and.right", color: .orange) { }
                ActionButton(title: "System Performance", icon: "chart.bar.xaxis", color: .orange) { }

                Text("SYSTEM UTILITIES").sectionTitle()
                HStack { Label("Fleet", systemImage: "airplane"); Spacer(); Text(session.aircraft?.model ?? "Unknown").foregroundStyle(.secondary) }
                    .card()
            }
            .padding(16)
        }
        .background(MVDTheme.background.ignoresSafeArea())
    }
}

struct ActionButton: View {
    let title: String
    let icon: String
    let color: Color
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Label(title, systemImage: icon).font(.headline.weight(.bold)).frame(maxWidth: .infinity, alignment: .leading)
        }
        .buttonStyle(.borderedProminent).tint(color).controlSize(.large)
    }
}

// MARK: - Search

struct SearchView: View {
    let session: MVDSession
    @ObservedObject var store: MVDLocalStore
    @State private var eicas = ""
    @State private var fim = ""
    @State private var maint = ""
    @State private var manual = "AMM"
    @State private var selectedSeat = ""
    @State private var selectedCMM = ""
    @State private var resultShown = false
    @State private var results: [MVDTrainingPayload] = []
    @State private var resultIndex = 0
    @State private var searchStatus = ""
    @State private var selectedPhotos: [PhotosPickerItem] = []
    @State private var sourceImage: UIImage?
    @State private var extractedImage: UIImage?
    @State private var showCamera = false
    @State private var showAppLibrary = false
    @State private var showExtractor = false
    @State private var imageStatus = "No image selected"
    private var manuals: [String] {
        var values = ["AMM", "AIPC", "WDM", "FIM", "CMM", "MEL", "SRM", "IFE"]
        if session.aircraft?.model.contains("777-300") == true {
            values.append("AARD-300")
        } else {
            values.append("AARD-200")
        }
        return values
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                MVDLogo().frame(width: 72, height: 72)
                Text("VISUAL INTELLIGENCE SEARCH").font(.title3.weight(.black))
                Text("Aircraft: \(session.nose) • \(session.aircraft?.model ?? "B777-300")").foregroundStyle(.secondary)
                HStack {
                    Label("LOCAL TRAINING: \(store.training.count) RECORDS", systemImage: "externaldrive.fill")
                        .font(.caption.weight(.bold)).foregroundStyle(.green)
                    Spacer()
                    Button("RELOAD") { store.loadPrivateTrainingIndex() }
                        .font(.caption.weight(.bold)).buttonStyle(.bordered)
                }
                Text("IMAGE SEARCH / EXTRACTION").sectionTitle()
                Group {
                    if let sourceImage {
                        HStack(alignment: .top, spacing: 10) {
                            MVDImagePreview(title: "ORIGINAL", image: sourceImage)
                            if let extractedImage {
                                MVDImagePreview(title: "EXTRACTED PIECE", image: extractedImage)
                            } else {
                                VStack(spacing: 8) {
                                    Text("EXTRACTED PIECE").font(.caption.weight(.bold)).foregroundStyle(.secondary)
                                    RoundedRectangle(cornerRadius: 10)
                                        .fill(Color.black.opacity(0.55))
                                        .overlay(Text("Tap EXTRACT PIECE").font(.caption).foregroundStyle(.secondary))
                                }
                                .frame(maxWidth: .infinity, minHeight: 300)
                            }
                        }
                        .frame(maxWidth: .infinity, minHeight: 320)
                    } else {
                        RoundedRectangle(cornerRadius: 12)
                            .fill(Color.black.opacity(0.55))
                            .frame(maxWidth: .infinity, minHeight: 320)
                            .overlay(Text("PHOTO PREVIEW\nCAMERA OR PHOTO LIBRARY").multilineTextAlignment(.center).foregroundStyle(.secondary))
                    }
                }
                .overlay(RoundedRectangle(cornerRadius: 12).stroke(.blue.opacity(0.65), lineWidth: 1))
                HStack {
                    if UIImagePickerController.isSourceTypeAvailable(.camera) {
                        Button { showCamera = true } label: { Label("CAMERA", systemImage: "camera") }
                            .buttonStyle(.borderedProminent)
                    }
                    PhotosPicker(selection: $selectedPhotos, maxSelectionCount: 1, matching: .images) {
                        Label("PHOTO LIBRARY", systemImage: "photo.on.rectangle")
                    }.buttonStyle(.bordered)
                    Button { showAppLibrary = true } label: {
                        Label("APP LIBRARY", systemImage: "folder")
                    }.buttonStyle(.bordered)
                    if sourceImage != nil {
                        Button("EXTRACT PIECE") { showExtractor = true }.buttonStyle(.borderedProminent)
                    }
                }
                Text(imageStatus).font(.caption).foregroundStyle(.green)
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 74), spacing: 8)], spacing: 8) {
                    ForEach(manuals, id: \.self) { item in
                        Button(item) { manual = item }
                            .buttonStyle(.borderedProminent)
                            .tint(manual == item ? .blue : .gray)
                    }
                }
                cmmSelector
                TextField("EICAS MESSAGE", text: $eicas)
                    .textFieldStyle(.roundedBorder)
                    .textInputAutocapitalization(.characters)
                    .autocorrectionDisabled()
                    .onChange(of: eicas) { value in eicas = value.uppercased() }
                TextField("FIM CODE (XX-XX-XX)", text: Binding(
                    get: { fim }, set: { fim = MVDSearchFormatter.fim($0) }
                ))
                .textFieldStyle(.roundedBorder)
                .textInputAutocapitalization(.characters)
                .autocorrectionDisabled()
                TextField("MAINT MSG (XX-XXXX)", text: Binding(
                    get: { maint }, set: { maint = MVDSearchFormatter.maint($0) }
                ))
                .textFieldStyle(.roundedBorder)
                .textInputAutocapitalization(.characters)
                .autocorrectionDisabled()
                Button {
                    let hasTextQuery = !eicas.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || !fim.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || !maint.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                    if !hasTextQuery, let context = sourceImage {
                        results = store.searchByImages(context: context, extracted: extractedImage, manual: manual, nose: session.nose, cmmNumber: selectedCMM)
                    } else {
                        results = store.search(eicas: eicas, fim: fim, maint: maint, manual: manual, nose: session.nose, cmmNumber: selectedCMM)
                    }
                    resultIndex = 0
                    searchStatus = results.isEmpty
                        ? (store.hasMatchOutsideManual(eicas: eicas, fim: fim, maint: maint, manual: manual, nose: session.nose, cmmNumber: selectedCMM)
                            ? "NOT FOUND IN \(manual)"
                            : (store.hasTraining(for: manual, nose: session.nose) ? "NO RESULTS FOUND" : "FOLDER NOT FOUND"))
                        : "MATCH FOUND"
                    resultShown = true
                } label: { Label("SEARCH", systemImage: "magnifyingglass").frame(maxWidth: .infinity) }
                    .buttonStyle(.borderedProminent).controlSize(.large)
                    .disabled((eicas.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && fim.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && maint.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && extractedImage == nil) || (manual == "CMM" && selectedCMM.isEmpty))
                if resultShown {
                    if results.indices.contains(resultIndex) {
                        SearchResult(
                            payload: results[resultIndex],
                            manual: manual,
                            eicas: eicas,
                            fim: fim,
                            maint: maint,
                            store: store,
                            status: searchStatus,
                            position: resultIndex + 1,
                            total: results.count,
                            onNegativeFeedback: {
                                store.registerSearchFeedback(for: results[resultIndex], positive: false)
                                guard resultIndex + 1 < results.count else {
                                    searchStatus = "NO MORE MATCHES"
                                    return
                                }
                                resultIndex += 1
                                searchStatus = "NEXT MATCH"
                            }
                        )
                    } else {
                        Text(searchStatus).font(.headline).foregroundStyle(searchStatus == "FOLDER NOT FOUND" ? .red : .yellow).card()
                    }
                }
            }
            .padding(16)
        }
        .background(MVDTheme.background.ignoresSafeArea())
        .onChange(of: session.nose) { _ in
            if manual.hasPrefix("AARD") { manual = "AMM" }
        }
        .onChange(of: selectedPhotos) { items in
            guard let item = items.first else { return }
            Task {
                if let data = try? await item.loadTransferable(type: Data.self), let image = UIImage(data: data) {
                    await MainActor.run { sourceImage = image; extractedImage = nil; imageStatus = "Full image loaded locally" }
                }
            }
        }
        .sheet(isPresented: $showCamera) {
            CameraPicker { image in
                if let image { sourceImage = image; extractedImage = nil; imageStatus = "Camera image loaded locally" }
                showCamera = false
            }
        }
        .sheet(isPresented: $showAppLibrary) {
            AppLibraryPicker { image, name in
                sourceImage = image
                extractedImage = nil
                imageStatus = "App image loaded locally: \(name)"
                showAppLibrary = false
            }
        }
        .sheet(isPresented: $showExtractor) {
            if let image = sourceImage {
                ImageExtractionView(image: image) { cropped in
                    extractedImage = cropped
                    imageStatus = "Piece extracted locally; SEARCH is ready"
                    showExtractor = false
                } onCancel: { showExtractor = false }
            }
        }
    }

    @ViewBuilder
    private var cmmSelector: some View {
        if manual == "CMM" {
            let model = session.aircraft?.model ?? ""
            let seats = MVDLocalSeatCatalog.seats(for: session.nose)
            VStack(alignment: .leading, spacing: 8) {
                Text("CMM APPLICABILITY / SEAT").font(.caption.weight(.bold)).foregroundStyle(.secondary)
                Picker("SEAT", selection: $selectedSeat) {
                    Text("SELECT SEAT").tag("")
                    ForEach(seats, id: \.self) { Text($0).tag($0) }
                }
                .pickerStyle(.menu)
                .onChange(of: selectedSeat) { seat in
                    guard !seat.isEmpty,
                          let configuration = MVDLocationData.configuration(manufacturer: session.aircraft?.manufacturer ?? "Boeing", model: model, nose: session.nose) else {
                        selectedCMM = ""
                        return
                    }
                    selectedCMM = MVDLocationData.resolveCMM(for: MVDCMMLocationSelection(domain: .seat, location: seat), configuration: configuration) ?? ""
                }
                if selectedCMM.isEmpty {
                    Text("CMM will be resolved from the selected seat")
                        .font(.caption).foregroundStyle(.secondary)
                } else {
                    Text("ROUTE: CMM \(selectedCMM)")
                        .font(.caption).foregroundStyle(.green)
                }
            }
            .padding(10)
            .background(Color.black.opacity(0.22))
            .clipShape(RoundedRectangle(cornerRadius: 10))
        }
    }
}

private struct AppLibraryPicker: View {
    let onSelect: (UIImage, String) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var files: [URL] = []

    private let columns = [GridItem(.adaptive(minimum: 110), spacing: 12)]

    var body: some View {
        NavigationStack {
            Group {
                if files.isEmpty {
                    VStack(spacing: 10) {
                        Image(systemName: "photo.on.rectangle.angled").font(.largeTitle)
                        Text("No images in SmartLookApp").font(.headline)
                        Text("Copy JPG or PNG files into SmartLookApp Documents using Apple Devices.")
                            .font(.caption).multilineTextAlignment(.center).foregroundStyle(.secondary)
                    }.padding()
                } else {
                    ScrollView {
                        LazyVGrid(columns: columns, spacing: 12) {
                            ForEach(files, id: \.path) { file in
                                Button {
                                    if let image = UIImage(contentsOfFile: file.path) {
                                        onSelect(image, file.lastPathComponent)
                                    }
                                } label: {
                                    VStack(alignment: .leading, spacing: 5) {
                                        if let image = UIImage(contentsOfFile: file.path) {
                                            Image(uiImage: image).resizable().scaledToFill()
                                                .frame(height: 105).clipped().cornerRadius(8)
                                        } else {
                                            Color.gray.frame(height: 105).cornerRadius(8)
                                        }
                                        Text(file.lastPathComponent).font(.caption2).lineLimit(2)
                                    }
                                }.buttonStyle(.plain)
                            }
                        }.padding()
                    }
                }
            }
            .navigationTitle("SmartLookApp Library")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() } }
            }
        }
        .onAppear { files = appImageFiles() }
    }

    private func appImageFiles() -> [URL] {
        let root = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        let urls = (FileManager.default.enumerator(at: root, includingPropertiesForKeys: [.isRegularFileKey])?
            .compactMap { $0 as? URL }) ?? []
        return urls.filter { ["jpg", "jpeg", "png", "heic"].contains($0.pathExtension.lowercased()) }
            .sorted { $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending }
    }
}

private struct MVDImagePreview: View {
    let title: String
    let image: UIImage

    var body: some View {
        VStack(spacing: 8) {
            Text(title).font(.caption.weight(.bold)).foregroundStyle(.secondary)
            Image(uiImage: image)
                .resizable()
                .scaledToFit()
                .frame(maxWidth: .infinity, minHeight: 300, maxHeight: 430)
                .background(Color.black)
                .clipShape(RoundedRectangle(cornerRadius: 10))
        }
        .frame(maxWidth: .infinity)
    }
}

private enum MVDSearchFormatter {
    /// Mirrors Android v12.2: eight alphanumeric characters, separators after positions 3 and 6.
    static func fim(_ value: String) -> String {
        format(value, maximum: 8, separatorAfter: [3, 6])
    }

    /// Mirrors Android v12.2: seven alphanumeric characters, separator after position 2.
    static func maint(_ value: String) -> String {
        format(value, maximum: 7, separatorAfter: [2])
    }

    private static func format(_ value: String, maximum: Int, separatorAfter: Set<Int>) -> String {
        let characters = value.filter { $0.isLetter || $0.isNumber }
            .uppercased().prefix(maximum)
        var result = ""
        for (index, character) in characters.enumerated() {
            if separatorAfter.contains(index) { result.append("-") }
            result.append(character)
        }
        return result
    }
}

struct SearchResult: View {
    let payload: MVDTrainingPayload
    let manual: String
    let eicas: String
    let fim: String
    let maint: String
    @ObservedObject var store: MVDLocalStore
    let status: String
    let position: Int
    let total: Int
    let onNegativeFeedback: () -> Void
    @State private var isSpeaking = false
    @State private var feedback: Bool?
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("AI EXTRACTED", systemImage: "sparkles").font(.caption.weight(.bold)).foregroundStyle(.purple)
            Text("ATA \(payload.ataChapter.isEmpty ? "—" : payload.ataChapter)\(payload.subAta.isEmpty ? "" : "-\(payload.subAta)")").font(.title2.weight(.black))
            if !payload.partName.isEmpty { Text(payload.partName).font(.headline).foregroundStyle(.blue) }
            Text("Manual: \(payload.manualType.isEmpty ? "—" : payload.manualType) • EICAS: \(payload.eicasMessage.isEmpty ? "—" : payload.eicasMessage)")
            Text("FIM: \(payload.faultCode.isEmpty ? "—" : payload.faultCode) • MAINT: \(payload.matMessage.isEmpty ? "—" : payload.matMessage)").foregroundStyle(.secondary)
            if let url = payload.documentURL {
                Link(destination: url) { Label("OPEN DOCUMENT", systemImage: "link") }
            } else {
                Label("DOCUMENT LINK NOT AVAILABLE", systemImage: "link.slash").foregroundStyle(.secondary)
            }
            if let related = payload.relatedDocumentURL {
                Link(destination: related) { Label("RELATED DOCUMENT / CHECK LINK", systemImage: "link") }.foregroundStyle(.green)
            }
            Text(status).font(.caption.weight(.bold)).foregroundStyle(status == "MATCH FOUND" ? .green : .yellow)
            if total > 1 {
                Text("MATCH \\(position) OF \\(total)").font(.caption2.weight(.bold)).foregroundStyle(.secondary)
            }
            HStack {
                Text("Was this result useful?").font(.caption).foregroundStyle(.secondary)
                Spacer()
                Button { feedback = true; store.registerSearchFeedback(for: payload, positive: true) } label: {
                    Image(systemName: feedback == true ? "hand.thumbsup.fill" : "hand.thumbsup")
                }.tint(.green)
                Button { feedback = false; onNegativeFeedback() } label: {
                    Image(systemName: feedback == false ? "hand.thumbsdown.fill" : "hand.thumbsdown")
                }.tint(.red)
            }
            Button {
                if isSpeaking {
                    MVDLocalSpeech.shared.stop()
                    isSpeaking = false
                } else {
                    MVDLocalSpeech.shared.speak(payload)
                    isSpeaking = true
                }
            } label: {
                Label(isSpeaking ? "STOP LOCAL VOICE" : "READ RESULT ALOUD", systemImage: isSpeaking ? "stop.circle" : "speaker.wave.2")
            }
        }
        .card()
    }
}

// MARK: - Training

struct TrainingView: View {
    let session: MVDSession
    @ObservedObject var store: MVDLocalStore
    @State private var partName = ""
    @State private var faultCode = ""
    @State private var page = ""
    @State private var eicas = ""
    @State private var level = ""
    @State private var description = ""
    @State private var rii = false
    @State private var lmp = false
    @State private var etops = false
    @State private var selectedSeat = ""
    @State private var saved = false
    @State private var selectedPhotos: [PhotosPickerItem] = []
    @State private var importedPhotoNames: [String] = []
    @State private var photoStatus = ""
    @State private var extractedText = ""
    @State private var showCamera = false

    private func importPhotos(_ items: [PhotosPickerItem]) {
        let limited = Array(items.prefix(10))
        importedPhotoNames = limited.indices.map { "local-photo-\($0 + 1)" }
        photoStatus = "Preparing local photo storage…"
        Task {
            let folder = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
                .appendingPathComponent("TrainingData", isDirectory: true)
                .appendingPathComponent(session.nose, isDirectory: true)
            try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            var savedCount = 0
            var extractedParts: [String] = []
            for (index, item) in limited.enumerated() {
                if let data = try? await item.loadTransferable(type: Data.self) {
                    let destination = folder.appendingPathComponent("local-photo-\(index + 1).jpg")
                    try? data.write(to: destination, options: .atomic)
                    let text = await MVDLocalExtraction.text(from: data)
                    if !text.isEmpty { extractedParts.append(text) }
                    savedCount += 1
                }
            }
            let finalCount = savedCount
            let finalText = extractedParts.joined(separator: " ")
            await MainActor.run {
                extractedText = finalText
                photoStatus = "\(finalCount) photo(s) staged locally for \(session.nose)."
            }
        }
    }

    private func saveCapturedImage(_ image: UIImage) {
        guard let data = image.jpegData(compressionQuality: 0.9) else { return }
        let folder = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("TrainingData", isDirectory: true)
            .appendingPathComponent(session.nose, isDirectory: true)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let index = importedPhotoNames.count + 1
        let destination = folder.appendingPathComponent("camera-photo-\(index).jpg")
        try? data.write(to: destination, options: .atomic)
        importedPhotoNames.append("camera-photo-\(index)")
        photoStatus = "Camera photo staged locally for \(session.nose)."
    }

    var body: some View {
        Form {
            Section("AI TRAINING CENTER") {
                MVDLogo().frame(width: 72, height: 72)
                Text("ROOT: Application Support / TrainingData").font(.caption).foregroundStyle(.green)
                Text("Aircraft: \(session.nose) • \(session.aircraft?.model ?? "B777-300")")
            }
            Section("EDIT EXISTING DATA") { TextField("PASTE JSON FILENAME TO EDIT", text: .constant("")); Button("LOAD") { } }
            Section("PHOTO LABELING (MAX 10)") {
                if UIImagePickerController.isSourceTypeAvailable(.camera) {
                    Button { showCamera = true } label: {
                        Label("CAPTURE WITH CAMERA", systemImage: "camera")
                    }
                }
                PhotosPicker(selection: $selectedPhotos, maxSelectionCount: 10, matching: .images) {
                    Label("SELECT PHOTOS", systemImage: "photo.on.rectangle.angled")
                }
                .onChange(of: selectedPhotos) { newItems in importPhotos(newItems) }
                if importedPhotoNames.isEmpty {
                    Text("Photos remain local to this device in this MVD step.").font(.caption).foregroundStyle(.secondary)
                } else {
                    ForEach(importedPhotoNames, id: \.self) { name in
                        Text(name).font(.caption).foregroundStyle(.secondary)
                    }
                    Text(photoStatus).font(.caption).foregroundStyle(.green)
                    if !extractedText.isEmpty {
                        Text("AI EXTRACTED (LOCAL OCR): \(extractedText)")
                            .font(.caption)
                            .foregroundStyle(.blue)
                    }
                }
            }
            Section("SEAT / CMM LOCATOR") {
                let seats = MVDLocalSeatCatalog.seats(for: session.nose)
                if seats.isEmpty {
                    Text("Import PrivateFleet/seat-\(session.nose).json to show the complete seat list.")
                        .font(.caption).foregroundStyle(.secondary)
                } else {
                    Picker("Seat", selection: $selectedSeat) {
                        Text("Select seat").tag("")
                        ForEach(seats, id: \.self) { Text($0).tag($0) }
                    }
                    .pickerStyle(.menu)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            Section("MANUAL LINKS QUEUE") { TextField("PASTE BOEING LINK", text: .constant("")); HStack { TextField("ATA", text: .constant("")); TextField("SUB-ATA", text: .constant("")) }; Button("ADD TO QUEUE (+)") { } }
            Section("GENERAL INFORMATION") {
                TextField("PART NAME", text: $partName)
                HStack { TextField("FAULT CODE", text: $faultCode); TextField("PAGE #", text: $page) }
                HStack { TextField("EICAS MESSAGE", text: $eicas); TextField("LEVEL", text: $level) }
                TextField("DESCRIPTION / NOTES", text: $description, axis: .vertical).lineLimit(2...5)
            }
            Section("SAFETY CRITICAL ITEMS") {
                Toggle("RII", isOn: $rii); Toggle("LMP", isOn: $lmp); Toggle("ETOPS", isOn: $etops)
            }
            Button {
                store.saveTraining(MVDTrainingPayload(
                    aircraftNose: session.nose,
                    model: session.aircraft?.model ?? "N/A",
                    customerCode: session.aircraft?.customer ?? "DEMO",
                    manualType: "AMM",
                    ataChapter: faultCode.isEmpty ? "N/A" : faultCode,
                    partName: partName.isEmpty ? "Sanitized component" : partName,
                    faultCode: faultCode,
                    eicasMessage: eicas,
                    description: description.isEmpty ? "Local MVD training record" : description,
                    imageFiles: importedPhotoNames
                ))
                saved = true
            } label: { Label("SAVE ALL & COMPRESS DATA", systemImage: "externaldrive.badge.checkmark") }
            if saved { Text("Sanitized training record staged locally.").foregroundStyle(.green) }
        }
        .scrollContentBackground(.hidden)
        .background(MVDTheme.background.ignoresSafeArea())
        .sheet(isPresented: $showCamera) {
            CameraPicker { image in
                if let image { saveCapturedImage(image) }
                showCamera = false
            }
        }
    }
}

private struct ImageExtractionView: View {
    let image: UIImage
    let onAccept: (UIImage) -> Void
    let onCancel: () -> Void
    private var visionImage: UIImage { image.normalizedForVision() }
    @State private var selectedPoint: CGPoint?
    @State private var isProcessing = false
    @State private var extractionMessage = "Tap the piece you want to extract"

    var body: some View {
        NavigationStack {
            GeometryReader { proxy in
                ZStack {
                    Color.black
                    Image(uiImage: visionImage).resizable().scaledToFit()
                    if let selectedPoint {
                        Circle().fill(.cyan).frame(width: 22, height: 22)
                            .overlay(Circle().stroke(.white, lineWidth: 2))
                            .position(
                                x: displayedImageRect(in: proxy.size).minX + selectedPoint.x * displayedImageRect(in: proxy.size).width,
                                y: displayedImageRect(in: proxy.size).minY + selectedPoint.y * displayedImageRect(in: proxy.size).height
                            )
                    }
                    if isProcessing { ProgressView().tint(.white).scaleEffect(1.5) }
                }
                .contentShape(Rectangle())
                .gesture(DragGesture(minimumDistance: 0).onEnded { value in
                    guard !isProcessing else { return }
                    let imageRect = displayedImageRect(in: proxy.size)
                    guard imageRect.contains(value.location) else { return }
                    let point = CGPoint(
                        x: min(max((value.location.x - imageRect.minX) / imageRect.width, 0), 1),
                        y: min(max((value.location.y - imageRect.minY) / imageRect.height, 0), 1)
                    )
                    selectedPoint = point
                    extractionMessage = "Segmenting the tapped piece…"
                    segment(at: point)
                })
            }
            .navigationTitle("EXTRACT SILHOUETTE")
            .safeAreaInset(edge: .bottom) {
                VStack(spacing: 8) {
                    Text(extractionMessage).font(.caption).foregroundStyle(.white).multilineTextAlignment(.center)
                    Button {
                        if let selectedPoint { segment(at: selectedPoint) }
                    } label: { Label("RETRY EXTRACTION", systemImage: "arrow.clockwise") }
                    .buttonStyle(.borderedProminent).disabled(isProcessing || selectedPoint == nil)
                }.padding().background(.black.opacity(0.82))
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel", action: onCancel) }
            }
        }
    }

    private func segment(at point: CGPoint) {
        guard !isProcessing else { return }
        isProcessing = true
        extractionMessage = "Segmenting piece…"
        DispatchQueue.global(qos: .userInitiated).async {
            let extracted = autoreleasepool {
                MVDMobileSAM.shared.extract(visionImage, normalizedPoint: point)
            }
            DispatchQueue.main.async {
                isProcessing = false
                if let extracted {
                    extractionMessage = "Silhouette extracted on black background"
                    onAccept(extracted)
                } else {
                    extractionMessage = "Could not segment that point; tap the piece and retry"
                }
            }
        }
    }

    private func displayedImageRect(in size: CGSize) -> CGRect {
        let imageSize = visionImage.size
        guard imageSize.width > 0, imageSize.height > 0 else { return .zero }
        let scale = min(size.width / imageSize.width, size.height / imageSize.height)
        let displayed = CGSize(width: imageSize.width * scale, height: imageSize.height * scale)
        return CGRect(
            x: (size.width - displayed.width) / 2,
            y: (size.height - displayed.height) / 2,
            width: displayed.width,
            height: displayed.height
        )
    }
}

extension UIImage {
    /// Photos from the iPad can carry a camera orientation in metadata while the
    /// underlying CGImage remains unrotated. Render once with orientation .up so
    /// the visible tap coordinates and Vision coordinates use the same pixels.
    func normalizedForVision() -> UIImage {
        guard imageOrientation != .up else { return self }
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = scale
        return UIGraphicsImageRenderer(size: size, format: format).image { _ in
            draw(in: CGRect(origin: .zero, size: size))
        }
    }

    /// Bounds the temporary segmentation image to avoid memory spikes on iPad
    /// when the user retries several extractions in one session.
    func downsampled(maxDimension: CGFloat) -> UIImage {
        let longestSide = max(size.width, size.height)
        guard longestSide > maxDimension, longestSide > 0 else { return self }
        let factor = maxDimension / longestSide
        let targetSize = CGSize(width: max(1, size.width * factor), height: max(1, size.height * factor))
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = 1
        return UIGraphicsImageRenderer(size: targetSize, format: format).image { _ in
            draw(in: CGRect(origin: .zero, size: targetSize))
        }
    }
}

private enum MVDImageExtractor {
    static func extract(_ image: UIImage, normalizedPoint: CGPoint?) -> UIImage? {
        guard #available(iOS 17.0, *), let cgImage = image.cgImage else { return nil }
        let request = VNGenerateForegroundInstanceMaskRequest()
        let handler = VNImageRequestHandler(cgImage: cgImage, orientation: .up, options: [:])
        do {
            try handler.perform([request])
            guard let observation = request.results?.first as? VNInstanceMaskObservation else { return nil }
            let instances: IndexSet
            if let normalizedPoint {
                // Vision uses a bottom-left origin; the UI point uses a top-left origin.
                let visionPoint = CGPoint(x: normalizedPoint.x, y: 1 - normalizedPoint.y)
                let maskBuffer = observation.instanceMask
                let width = CVPixelBufferGetWidth(maskBuffer)
                let height = CVPixelBufferGetHeight(maskBuffer)
                let pixelX = min(max(Int(visionPoint.x * CGFloat(width)), 0), width - 1)
                let pixelY = min(max(Int(visionPoint.y * CGFloat(height)), 0), height - 1)
                CVPixelBufferLockBaseAddress(maskBuffer, .readOnly)
                defer { CVPixelBufferUnlockBaseAddress(maskBuffer, .readOnly) }
                guard let baseAddress = CVPixelBufferGetBaseAddress(maskBuffer) else { return nil }
                let bytesPerRow = CVPixelBufferGetBytesPerRow(maskBuffer)
                let pixels = baseAddress.assumingMemoryBound(to: UInt8.self)
                var selectedInstance: UInt8 = 0
                // A tap can land on an anti-aliased edge. Search a small neighborhood,
                // while still preferring the exact tapped pixel.
                for radius in 0...12 where selectedInstance == 0 {
                    for offsetY in -radius...radius where selectedInstance == 0 {
                        for offsetX in -radius...radius {
                            let x = pixelX + offsetX
                            let y = pixelY + offsetY
                            guard x >= 0, x < width, y >= 0, y < height else { continue }
                            let value = pixels[y * bytesPerRow + x]
                            if value > 0 {
                                selectedInstance = value
                                break
                            }
                        }
                    }
                }
                guard selectedInstance > 0 else { return nil }
                instances = IndexSet(integer: Int(selectedInstance))
            } else {
                instances = observation.allInstances
            }
            guard let mask = try? observation.generateScaledMaskForImage(forInstances: instances, from: handler) else { return nil }
            let source = CIImage(cgImage: cgImage)
            let maskImage = CIImage(cvPixelBuffer: mask)
            let background = CIImage(color: .black).cropped(to: source.extent)
            let output = source.applyingFilter("CIBlendWithMask", parameters: [
                kCIInputBackgroundImageKey: background,
                kCIInputMaskImageKey: maskImage
            ])
            let context = CIContext()
            guard let result = context.createCGImage(output, from: output.extent) else { return nil }
            return UIImage(cgImage: result, scale: image.scale, orientation: image.imageOrientation)
        } catch {
            return nil
        }
    }
}

private struct CameraPicker: UIViewControllerRepresentable {
    let onImage: (UIImage?) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(onImage: onImage) }

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()
        picker.sourceType = .camera
        picker.delegate = context.coordinator
        picker.allowsEditing = false
        return picker
    }

    func updateUIViewController(_ uiViewController: UIImagePickerController, context: Context) {}

    final class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        let onImage: (UIImage?) -> Void

        init(onImage: @escaping (UIImage?) -> Void) { self.onImage = onImage }

        func imagePickerController(_ picker: UIImagePickerController, didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey : Any]) {
            onImage(info[.originalImage] as? UIImage)
        }

        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) { onImage(nil) }
    }
}

private enum MVDLocalExtraction {
    static func text(from data: Data) async -> String {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else { return "" }

        return await withCheckedContinuation { continuation in
            let request = VNRecognizeTextRequest { request, _ in
                let observations = request.results as? [VNRecognizedTextObservation] ?? []
                let text = observations.compactMap { $0.topCandidates(1).first?.string }.joined(separator: " ")
                continuation.resume(returning: text)
            }
            request.recognitionLevel = .fast
            request.usesLanguageCorrection = false
            DispatchQueue.global(qos: .userInitiated).async {
                try? VNImageRequestHandler(cgImage: image, options: [:]).perform([request])
            }
        }
    }
}

private final class MVDLocalSpeech {
    static let shared = MVDLocalSpeech()
    private let synthesizer = AVSpeechSynthesizer()

    func speak(_ payload: MVDTrainingPayload) {
        synthesizer.stopSpeaking(at: .immediate)
        let text = "ATA \(payload.ataChapter). \(payload.partName). EICAS \(payload.eicasMessage). Fault code \(payload.faultCode)."
        let utterance = AVSpeechUtterance(string: text)
        utterance.rate = 0.48
        synthesizer.speak(utterance)
    }

    func stop() { synthesizer.stopSpeaking(at: .immediate) }
}

// MARK: - Audit

struct AuditView: View {
    let session: MVDSession
    @ObservedObject var store: MVDLocalStore
    @State private var client = "AA"

    var body: some View {
        List {
            Section {
                HStack { Text("AUDIT CHECKLIST").font(.headline.weight(.black)); Spacer(); Picker("Client", selection: $client) { Text("AA").tag("AA"); Text("DEMO").tag("DEMO") }.labelsHidden() }
            }
            Section("INDEX • PART NAME • DONE") {
                ForEach(store.audit) { item in
                    Button { store.toggleAudit(id: item.id) } label: {
                        HStack { Text(item.ucid).font(.caption.weight(.bold)).foregroundStyle(.purple); Text(item.title).font(.subheadline); Spacer(); Image(systemName: item.isDone ? "checkmark.square.fill" : "square").foregroundStyle(item.isDone ? .green : .secondary) }
                    }
                }
            }
            Section { Text("Selected aircraft: \(session.nose) • \(session.aircraft?.model ?? "B777-300")").font(.caption).foregroundStyle(.secondary) }
        }
        .scrollContentBackground(.hidden)
        .background(MVDTheme.background.ignoresSafeArea())
    }
}

private extension View {
    func card() -> some View { self.padding(14).background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 12)) }
    func sectionTitle() -> some View { self.font(.caption.weight(.bold)).foregroundStyle(.secondary) }
}

private enum MVDTheme {
    /// Dark graphite/metal treatment matching the Android v12.2 visual language.
    static let background = LinearGradient(
        colors: [
            Color(red: 0.19, green: 0.21, blue: 0.23),
            Color(red: 0.10, green: 0.12, blue: 0.14),
            Color(red: 0.16, green: 0.17, blue: 0.18),
            Color(red: 0.07, green: 0.08, blue: 0.09)
        ],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )
}

#Preview { ContentView() }

import SwiftUI
import PhotosUI
import Foundation
import UIKit
import Vision
import ImageIO
import AVFoundation
import CoreImage

// MARK: - Sanitized MVD session

typealias MVDSampleAircraft = MVDFleetAircraft

private var sampleFleet: [MVDSampleAircraft] { MVDLocalFleetCatalog.load() }

struct MVDSession {
    var employeeID = "224170"
    var station = "CLT"
    var role = "MOC"
    var nose = "7LA"
    var aircraft: MVDSampleAircraft? { sampleFleet.first { $0.nose == nose } }
}

private struct MVDLogo: View {
    private var logoImage: UIImage? {
        guard let url = Bundle.main.url(forResource: "SmartLookAppLogo", withExtension: "png") else { return nil }
        return UIImage(contentsOfFile: url.path)
    }

    var body: some View {
        Group {
            if let logoImage {
                Image(uiImage: logoImage)
                    .resizable()
                    .scaledToFit()
            } else {
                Image(systemName: "airplane.circle.fill")
                    .resizable()
                    .scaledToFit()
                    .foregroundStyle(.blue)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 14))
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(.white.opacity(0.18)))
    }
}

struct ContentView: View {
    @State private var session: MVDSession?

    var body: some View {
        Group {
            if let session {
                MainShell(session: session)
            } else {
                LoginView { session = $0 }
            }
        }
        .preferredColorScheme(.dark)
    }
}

// MARK: - Login

struct LoginView: View {
    let onLogin: (MVDSession) -> Void
    @State private var employeeID = ""
    @State private var nose = ""
    @State private var station = ""
    @State private var password = ""
    @State private var error: String?

    private let stations = ["CLT", "DFW", "EZE", "GIG", "GRU", "JFK", "LHR", "MIA", "PHI", "SCL"]

    var body: some View {
        ScrollView {
            VStack(spacing: 18) {
                MVDLogo()
                    .frame(width: 170, height: 170)
                    .padding(.top, 18)

                Text("Smart Lookapp")
                    .font(.system(size: 30, weight: .heavy))
                Text("AI-POWERED FLEET MAINTENANCE")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(.blue)

                VStack(alignment: .leading, spacing: 14) {
                    Label("ACCESS CONTROL", systemImage: "person.badge.key.fill")
                        .font(.headline.weight(.bold))

                    TextField("Employee ID", text: $employeeID)
                        .textFieldStyle(.roundedBorder)
                        .textInputAutocapitalization(.never)

                    TextField("Nose Number", text: $nose)
                        .textFieldStyle(.roundedBorder)
                        .textInputAutocapitalization(.characters)

                    Picker("Station", selection: $station) {
                        Text("Select station").tag("")
                        ForEach(stations, id: \.self) { Text($0).tag($0) }
                    }
                    .pickerStyle(.menu)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(10)
                    .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 8))

                    SecureField("Password", text: $password)
                        .textFieldStyle(.roundedBorder)

                    if let error {
                        Text(error)
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(.red)
                    }

                    Button("LOGIN") {
                        let cleanNose = nose.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
                        guard !employeeID.isEmpty, !cleanNose.isEmpty, !station.isEmpty, !password.isEmpty else {
                            error = "Complete Employee ID, Nose Number, Station and Password."
                            return
                        }
                        guard let auth = MVDLocalAuth.authenticate(employeeID: employeeID, password: password) else {
                            error = "Authentication failed for this MVD demo account."
                            return
                        }
                        guard sampleFleet.contains(where: { $0.nose == cleanNose }) else {
                            error = "Nose not found in the local MVD fleet."
                            return
                        }
                        onLogin(MVDSession(employeeID: employeeID.trimmingCharacters(in: .whitespacesAndNewlines), station: station, role: auth.role.rawValue, nose: cleanNose))
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
                    .frame(maxWidth: .infinity)
                }
                .padding(20)
                .background(Color(red: 0.09, green: 0.11, blue: 0.15), in: RoundedRectangle(cornerRadius: 16))
                .overlay(RoundedRectangle(cornerRadius: 16).stroke(.white.opacity(0.08)))
            }
            .padding(22)
        }
        .background(MVDTheme.background.ignoresSafeArea())
    }
}

// MARK: - Header and navigation shell

struct MainShell: View {
    @State var session: MVDSession
    @StateObject private var store = MVDLocalStore()
    @State private var selectedTab = 0
    @State private var showFleet = false

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                AppHeader(session: session) { showFleet = true }
                TabView(selection: $selectedTab) {
                    DashboardView(session: session, selectedTab: $selectedTab)
                        .tabItem { Label("Dashboard", systemImage: "square.grid.2x2.fill") }
                        .tag(0)
                    SearchView(session: session, store: store)
                        .tabItem { Label("Search", systemImage: "magnifyingglass") }
                        .tag(1)
                    TrainingView(session: session, store: store)
                        .tabItem { Label("Training", systemImage: "brain.head.profile") }
                        .tag(2)
                    AuditView(session: session, store: store)
                        .tabItem { Label("Audit", systemImage: "checklist") }
                        .tag(3)
                }
            }
            .background(MVDTheme.background.ignoresSafeArea())
            .sheet(isPresented: $showFleet) {
                FleetSelector(session: session) { chosen in
                    session.nose = chosen.nose
                    showFleet = false
                }
                .presentationDetents([.medium, .large])
            }
        }
    }
}

struct AppHeader: View {
    let session: MVDSession
    let onFleet: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text("SMART LOOKAPP").font(.system(size: 14, weight: .black))
                    Text(session.role).font(.system(size: 9, weight: .bold)).padding(.horizontal, 5).padding(.vertical, 3)
                        .background(.red, in: RoundedRectangle(cornerRadius: 4))
                }
                Text("AERONEXARES MAINTENANCE SYSTEMS")
                    .font(.system(size: 8, weight: .bold)).foregroundStyle(.secondary)
                HStack(spacing: 10) {
                    Label(session.employeeID, systemImage: "person.circle").font(.system(size: 10, weight: .bold))
                    Label(session.station, systemImage: "location.fill").font(.system(size: 10, weight: .bold))
                }
                .foregroundStyle(.secondary)
                Text("\(session.aircraft?.model ?? "N/A") • \(session.aircraft?.customer ?? "DEMO")")
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Button(action: onFleet) {
                VStack(spacing: 2) {
                    Text(session.nose).font(.system(size: 21, weight: .black)).foregroundStyle(.blue)
                    Text("FLEET ▾").font(.system(size: 9, weight: .black)).foregroundStyle(.white)
                }
                .padding(.horizontal, 10).padding(.vertical, 6)
                .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 8))
                .overlay(RoundedRectangle(cornerRadius: 8).stroke(.blue.opacity(0.5)))
            }
        }
        .padding(.horizontal, 14).padding(.vertical, 8)
        .background(MVDTheme.background)
    }
}

struct FleetSelector: View {
    let session: MVDSession
    let onSelect: (MVDSampleAircraft) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""

    var filtered: [MVDSampleAircraft] { sampleFleet.filter { query.isEmpty || $0.nose.localizedCaseInsensitiveContains(query) || $0.model.localizedCaseInsensitiveContains(query) } }

    var body: some View {
        NavigationStack {
            List(filtered) { aircraft in
                Button { onSelect(aircraft) } label: {
                    HStack {
                        Text(aircraft.nose).font(.headline).foregroundStyle(.blue)
                        VStack(alignment: .leading) { Text(aircraft.model); Text(aircraft.customer).font(.caption).foregroundStyle(.secondary) }
                        Spacer()
                        if aircraft.nose == session.nose { Image(systemName: "checkmark.circle.fill").foregroundStyle(.green) }
                    }
                }
            }
            .searchable(text: $query, prompt: "Search Nose (UA, DL, AF, LH, AA)...")
            .navigationTitle("AIRCRAFT SELECTOR")
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } } }
        }
    }
}

// MARK: - Dashboard

struct DashboardView: View {
    let session: MVDSession
    @Binding var selectedTab: Int

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text("AI ENGINE STATUS").sectionTitle()
                HStack {
                    Label("LOCAL / READY", systemImage: "checkmark.shield.fill").foregroundStyle(.green)
                    Spacer()
                    Text("Sanitized MVD").font(.caption).foregroundStyle(.secondary)
                }
                .card()

                Text("CORE OPERATIONS").sectionTitle()
                ActionButton(title: "AI Training", icon: "brain.head.profile", color: .blue) { selectedTab = 2 }
                ActionButton(title: "Visual Intelligence Search", icon: "camera.viewfinder", color: .blue) { selectedTab = 1 }
                ActionButton(title: "Audit Checklist", icon: "checklist", color: .purple) { selectedTab = 3 }

                Text("MANAGEMENT & ANALYTICS").sectionTitle()
                ActionButton(title: "MOC Control Panel", icon: "antenna.radiowaves.left.and.right", color: .orange) { }
                ActionButton(title: "System Performance", icon: "chart.bar.xaxis", color: .orange) { }

                Text("SYSTEM UTILITIES").sectionTitle()
                HStack { Label("Fleet", systemImage: "airplane"); Spacer(); Text(session.aircraft?.model ?? "Unknown").foregroundStyle(.secondary) }
                    .card()
            }
            .padding(16)
        }
        .background(MVDTheme.background.ignoresSafeArea())
    }
}

struct ActionButton: View {
    let title: String
    let icon: String
    let color: Color
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Label(title, systemImage: icon).font(.headline.weight(.bold)).frame(maxWidth: .infinity, alignment: .leading)
        }
        .buttonStyle(.borderedProminent).tint(color).controlSize(.large)
    }
}

// MARK: - Search

struct SearchView: View {
    let session: MVDSession
    @ObservedObject var store: MVDLocalStore
    @State private var eicas = ""
    @State private var fim = ""
    @State private var maint = ""
    @State private var manual = "AMM"
    @State private var selectedSeat = ""
    @State private var selectedCMM = ""
    @State private var resultShown = false
    @State private var results: [MVDTrainingPayload] = []
    @State private var resultIndex = 0
    @State private var searchStatus = ""
    @State private var selectedPhotos: [PhotosPickerItem] = []
    @State private var sourceImage: UIImage?
    @State private var extractedImage: UIImage?
    @State private var showCamera = false
    @State private var showAppLibrary = false
    @State private var showExtractor = false
    @State private var imageStatus = "No image selected"
    private var manuals: [String] {
        var values = ["AMM", "AIPC", "WDM", "FIM", "CMM", "MEL", "SRM", "IFE"]
        if session.aircraft?.model.contains("777-300") == true {
            values.append("AARD-300")
        } else {
            values.append("AARD-200")
        }
        return values
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                MVDLogo().frame(width: 72, height: 72)
                Text("VISUAL INTELLIGENCE SEARCH").font(.title3.weight(.black))
                Text("Aircraft: \(session.nose) • \(session.aircraft?.model ?? "B777-300")").foregroundStyle(.secondary)
                HStack {
                    Label("LOCAL TRAINING: \(store.training.count) RECORDS", systemImage: "externaldrive.fill")
                        .font(.caption.weight(.bold)).foregroundStyle(.green)
                    Spacer()
                    Button("RELOAD") { store.loadPrivateTrainingIndex() }
                        .font(.caption.weight(.bold)).buttonStyle(.bordered)
                }
                Text("IMAGE SEARCH / EXTRACTION").sectionTitle()
                Group {
                    if let sourceImage {
                        HStack(alignment: .top, spacing: 10) {
                            MVDImagePreview(title: "ORIGINAL", image: sourceImage)
                            if let extractedImage {
                                MVDImagePreview(title: "EXTRACTED PIECE", image: extractedImage)
                            } else {
                                VStack(spacing: 8) {
                                    Text("EXTRACTED PIECE").font(.caption.weight(.bold)).foregroundStyle(.secondary)
                                    RoundedRectangle(cornerRadius: 10)
                                        .fill(Color.black.opacity(0.55))
                                        .overlay(Text("Tap EXTRACT PIECE").font(.caption).foregroundStyle(.secondary))
                                }
                                .frame(maxWidth: .infinity, minHeight: 300)
                            }
                        }
                        .frame(maxWidth: .infinity, minHeight: 320)
                    } else {
                        RoundedRectangle(cornerRadius: 12)
                            .fill(Color.black.opacity(0.55))
                            .frame(maxWidth: .infinity, minHeight: 320)
                            .overlay(Text("PHOTO PREVIEW\nCAMERA OR PHOTO LIBRARY").multilineTextAlignment(.center).foregroundStyle(.secondary))
                    }
                }
                .overlay(RoundedRectangle(cornerRadius: 12).stroke(.blue.opacity(0.65), lineWidth: 1))
                HStack {
                    if UIImagePickerController.isSourceTypeAvailable(.camera) {
                        Button { showCamera = true } label: { Label("CAMERA", systemImage: "camera") }
                            .buttonStyle(.borderedProminent)
                    }
                    PhotosPicker(selection: $selectedPhotos, maxSelectionCount: 1, matching: .images) {
                        Label("PHOTO LIBRARY", systemImage: "photo.on.rectangle")
                    }.buttonStyle(.bordered)
                    Button { showAppLibrary = true } label: {
                        Label("APP LIBRARY", systemImage: "folder")
                    }.buttonStyle(.bordered)
                    if sourceImage != nil {
                        Button("EXTRACT PIECE") { showExtractor = true }.buttonStyle(.borderedProminent)
                    }
                }
                Text(imageStatus).font(.caption).foregroundStyle(.green)
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 74), spacing: 8)], spacing: 8) {
                    ForEach(manuals, id: \.self) { item in
                        Button(item) { manual = item }
                            .buttonStyle(.borderedProminent)
                            .tint(manual == item ? .blue : .gray)
                    }
                }
                cmmSelector
                TextField("EICAS MESSAGE", text: $eicas)
                    .textFieldStyle(.roundedBorder)
                    .textInputAutocapitalization(.characters)
                    .autocorrectionDisabled()
                    .onChange(of: eicas) { value in eicas = value.uppercased() }
                TextField("FIM CODE (XX-XX-XX)", text: Binding(
                    get: { fim }, set: { fim = MVDSearchFormatter.fim($0) }
                ))
                .textFieldStyle(.roundedBorder)
                .textInputAutocapitalization(.characters)
                .autocorrectionDisabled()
                TextField("MAINT MSG (XX-XXXX)", text: Binding(
                    get: { maint }, set: { maint = MVDSearchFormatter.maint($0) }
                ))
                .textFieldStyle(.roundedBorder)
                .textInputAutocapitalization(.characters)
                .autocorrectionDisabled()
                Button {
                    let hasTextQuery = !eicas.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || !fim.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || !maint.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                    if !hasTextQuery, let image = extractedImage ?? sourceImage {
                        results = store.searchByImage(image, manual: manual, nose: session.nose, cmmNumber: selectedCMM)
                    } else {
                        results = store.search(eicas: eicas, fim: fim, maint: maint, manual: manual, nose: session.nose, cmmNumber: selectedCMM)
                    }
                    resultIndex = 0
                    searchStatus = results.isEmpty
                        ? (store.hasMatchOutsideManual(eicas: eicas, fim: fim, maint: maint, manual: manual, nose: session.nose, cmmNumber: selectedCMM)
                            ? "NOT FOUND IN \(manual)"
                            : (store.hasTraining(for: manual, nose: session.nose) ? "NO RESULTS FOUND" : "FOLDER NOT FOUND"))
                        : "MATCH FOUND"
                    resultShown = true
                } label: { Label("SEARCH", systemImage: "magnifyingglass").frame(maxWidth: .infinity) }
                    .buttonStyle(.borderedProminent).controlSize(.large)
                    .disabled((eicas.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && fim.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && maint.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && extractedImage == nil) || (manual == "CMM" && selectedCMM.isEmpty))
                if resultShown {
                    if results.indices.contains(resultIndex) {
                        SearchResult(
                            payload: results[resultIndex],
                            manual: manual,
                            eicas: eicas,
                            fim: fim,
                            maint: maint,
                            store: store,
                            status: searchStatus,
                            position: resultIndex + 1,
                            total: results.count,
                            onNegativeFeedback: {
                                store.registerSearchFeedback(for: results[resultIndex], positive: false)
                                guard resultIndex + 1 < results.count else {
                                    searchStatus = "NO MORE MATCHES"
                                    return
                                }
                                resultIndex += 1
                                searchStatus = "NEXT MATCH"
                            }
                        )
                    } else {
                        Text(searchStatus).font(.headline).foregroundStyle(searchStatus == "FOLDER NOT FOUND" ? .red : .yellow).card()
                    }
                }
            }
            .padding(16)
        }
        .background(MVDTheme.background.ignoresSafeArea())
        .onChange(of: session.nose) { _ in
            if manual.hasPrefix("AARD") { manual = "AMM" }
        }
        .onChange(of: selectedPhotos) { items in
            guard let item = items.first else { return }
            Task {
                if let data = try? await item.loadTransferable(type: Data.self), let image = UIImage(data: data) {
                    await MainActor.run { sourceImage = image; extractedImage = nil; imageStatus = "Full image loaded locally" }
                }
            }
        }
        .sheet(isPresented: $showCamera) {
            CameraPicker { image in
                if let image { sourceImage = image; extractedImage = nil; imageStatus = "Camera image loaded locally" }
                showCamera = false
            }
        }
        .sheet(isPresented: $showAppLibrary) {
            AppLibraryPicker { image, name in
                sourceImage = image
                extractedImage = nil
                imageStatus = "App image loaded locally: \(name)"
                showAppLibrary = false
            }
        }
        .sheet(isPresented: $showExtractor) {
            if let image = sourceImage {
                ImageExtractionView(image: image) { cropped in
                    extractedImage = cropped
                    imageStatus = "Piece extracted locally; SEARCH is ready"
                    showExtractor = false
                } onCancel: { showExtractor = false }
            }
        }
    }

    @ViewBuilder
    private var cmmSelector: some View {
        if manual == "CMM" {
            let model = session.aircraft?.model ?? ""
            let seats = MVDLocalSeatCatalog.seats(for: session.nose)
            VStack(alignment: .leading, spacing: 8) {
                Text("CMM APPLICABILITY / SEAT").font(.caption.weight(.bold)).foregroundStyle(.secondary)
                Picker("SEAT", selection: $selectedSeat) {
                    Text("SELECT SEAT").tag("")
                    ForEach(seats, id: \.self) { Text($0).tag($0) }
                }
                .pickerStyle(.menu)
                .onChange(of: selectedSeat) { seat in
                    guard !seat.isEmpty,
                          let configuration = MVDLocationData.configuration(manufacturer: session.aircraft?.manufacturer ?? "Boeing", model: model, nose: session.nose) else {
                        selectedCMM = ""
                        return
                    }
                    selectedCMM = MVDLocationData.resolveCMM(for: MVDCMMLocationSelection(domain: .seat, location: seat), configuration: configuration) ?? ""
                }
                if selectedCMM.isEmpty {
                    Text("CMM will be resolved from the selected seat")
                        .font(.caption).foregroundStyle(.secondary)
                } else {
                    Text("ROUTE: CMM \(selectedCMM)")
                        .font(.caption).foregroundStyle(.green)
                }
            }
            .padding(10)
            .background(Color.black.opacity(0.22))
            .clipShape(RoundedRectangle(cornerRadius: 10))
        }
    }
}

private struct AppLibraryPicker: View {
    let onSelect: (UIImage, String) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var files: [URL] = []

    private let columns = [GridItem(.adaptive(minimum: 110), spacing: 12)]

    var body: some View {
        NavigationStack {
            Group {
                if files.isEmpty {
                    VStack(spacing: 10) {
                        Image(systemName: "photo.on.rectangle.angled").font(.largeTitle)
                        Text("No images in SmartLookApp").font(.headline)
                        Text("Copy JPG or PNG files into SmartLookApp Documents using Apple Devices.")
                            .font(.caption).multilineTextAlignment(.center).foregroundStyle(.secondary)
                    }.padding()
                } else {
                    ScrollView {
                        LazyVGrid(columns: columns, spacing: 12) {
                            ForEach(files, id: \.path) { file in
                                Button {
                                    if let image = UIImage(contentsOfFile: file.path) {
                                        onSelect(image, file.lastPathComponent)
                                    }
                                } label: {
                                    VStack(alignment: .leading, spacing: 5) {
                                        if let image = UIImage(contentsOfFile: file.path) {
                                            Image(uiImage: image).resizable().scaledToFill()
                                                .frame(height: 105).clipped().cornerRadius(8)
                                        } else {
                                            Color.gray.frame(height: 105).cornerRadius(8)
                                        }
                                        Text(file.lastPathComponent).font(.caption2).lineLimit(2)
                                    }
                                }.buttonStyle(.plain)
                            }
                        }.padding()
                    }
                }
            }
            .navigationTitle("SmartLookApp Library")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() } }
            }
        }
        .onAppear { files = appImageFiles() }
    }

    private func appImageFiles() -> [URL] {
        let root = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        let urls = (FileManager.default.enumerator(at: root, includingPropertiesForKeys: [.isRegularFileKey])?
            .compactMap { $0 as? URL }) ?? []
        return urls.filter { ["jpg", "jpeg", "png", "heic"].contains($0.pathExtension.lowercased()) }
            .sorted { $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending }
    }
}

private struct MVDImagePreview: View {
    let title: String
    let image: UIImage

    var body: some View {
        VStack(spacing: 8) {
            Text(title).font(.caption.weight(.bold)).foregroundStyle(.secondary)
            Image(uiImage: image)
                .resizable()
                .scaledToFit()
                .frame(maxWidth: .infinity, minHeight: 300, maxHeight: 430)
                .background(Color.black)
                .clipShape(RoundedRectangle(cornerRadius: 10))
        }
        .frame(maxWidth: .infinity)
    }
}

private enum MVDSearchFormatter {
    /// Mirrors Android v12.2: eight alphanumeric characters, separators after positions 3 and 6.
    static func fim(_ value: String) -> String {
        format(value, maximum: 8, separatorAfter: [3, 6])
    }

    /// Mirrors Android v12.2: seven alphanumeric characters, separator after position 2.
    static func maint(_ value: String) -> String {
        format(value, maximum: 7, separatorAfter: [2])
    }

    private static func format(_ value: String, maximum: Int, separatorAfter: Set<Int>) -> String {
        let characters = value.filter { $0.isLetter || $0.isNumber }
            .uppercased().prefix(maximum)
        var result = ""
        for (index, character) in characters.enumerated() {
            if separatorAfter.contains(index) { result.append("-") }
            result.append(character)
        }
        return result
    }
}

struct SearchResult: View {
    let payload: MVDTrainingPayload
    let manual: String
    let eicas: String
    let fim: String
    let maint: String
    @ObservedObject var store: MVDLocalStore
    let status: String
    let position: Int
    let total: Int
    let onNegativeFeedback: () -> Void
    @State private var isSpeaking = false
    @State private var feedback: Bool?
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("AI EXTRACTED", systemImage: "sparkles").font(.caption.weight(.bold)).foregroundStyle(.purple)
            Text("ATA \(payload.ataChapter.isEmpty ? "—" : payload.ataChapter)\(payload.subAta.isEmpty ? "" : "-\(payload.subAta)")").font(.title2.weight(.black))
            if !payload.partName.isEmpty { Text(payload.partName).font(.headline).foregroundStyle(.blue) }
            Text("Manual: \(payload.manualType.isEmpty ? "—" : payload.manualType) • EICAS: \(payload.eicasMessage.isEmpty ? "—" : payload.eicasMessage)")
            Text("FIM: \(payload.faultCode.isEmpty ? "—" : payload.faultCode) • MAINT: \(payload.matMessage.isEmpty ? "—" : payload.matMessage)").foregroundStyle(.secondary)
            if let url = payload.documentURL {
                Link(destination: url) { Label("OPEN DOCUMENT", systemImage: "link") }
            } else {
                Label("DOCUMENT LINK NOT AVAILABLE", systemImage: "link.slash").foregroundStyle(.secondary)
            }
            if let related = payload.relatedDocumentURL {
                Link(destination: related) { Label("RELATED DOCUMENT / CHECK LINK", systemImage: "link") }.foregroundStyle(.green)
            }
            Text(status).font(.caption.weight(.bold)).foregroundStyle(status == "MATCH FOUND" ? .green : .yellow)
            if total > 1 {
                Text("MATCH \\(position) OF \\(total)").font(.caption2.weight(.bold)).foregroundStyle(.secondary)
            }
            HStack {
                Text("Was this result useful?").font(.caption).foregroundStyle(.secondary)
                Spacer()
                Button { feedback = true; store.registerSearchFeedback(for: payload, positive: true) } label: {
                    Image(systemName: feedback == true ? "hand.thumbsup.fill" : "hand.thumbsup")
                }.tint(.green)
                Button { feedback = false; onNegativeFeedback() } label: {
                    Image(systemName: feedback == false ? "hand.thumbsdown.fill" : "hand.thumbsdown")
                }.tint(.red)
            }
            Button {
                if isSpeaking {
                    MVDLocalSpeech.shared.stop()
                    isSpeaking = false
                } else {
                    MVDLocalSpeech.shared.speak(payload)
                    isSpeaking = true
                }
            } label: {
                Label(isSpeaking ? "STOP LOCAL VOICE" : "READ RESULT ALOUD", systemImage: isSpeaking ? "stop.circle" : "speaker.wave.2")
            }
        }
        .card()
    }
}

// MARK: - Training

struct TrainingView: View {
    let session: MVDSession
    @ObservedObject var store: MVDLocalStore
    @State private var partName = ""
    @State private var faultCode = ""
    @State private var page = ""
    @State private var eicas = ""
    @State private var level = ""
    @State private var description = ""
    @State private var rii = false
    @State private var lmp = false
    @State private var etops = false
    @State private var selectedSeat = ""
    @State private var saved = false
    @State private var selectedPhotos: [PhotosPickerItem] = []
    @State private var importedPhotoNames: [String] = []
    @State private var photoStatus = ""
    @State private var extractedText = ""
    @State private var showCamera = false

    private func importPhotos(_ items: [PhotosPickerItem]) {
        let limited = Array(items.prefix(10))
        importedPhotoNames = limited.indices.map { "local-photo-\($0 + 1)" }
        photoStatus = "Preparing local photo storage…"
        Task {
            let folder = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
                .appendingPathComponent("TrainingData", isDirectory: true)
                .appendingPathComponent(session.nose, isDirectory: true)
            try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            var savedCount = 0
            var extractedParts: [String] = []
            for (index, item) in limited.enumerated() {
                if let data = try? await item.loadTransferable(type: Data.self) {
                    let destination = folder.appendingPathComponent("local-photo-\(index + 1).jpg")
                    try? data.write(to: destination, options: .atomic)
                    let text = await MVDLocalExtraction.text(from: data)
                    if !text.isEmpty { extractedParts.append(text) }
                    savedCount += 1
                }
            }
            let finalCount = savedCount
            let finalText = extractedParts.joined(separator: " ")
            await MainActor.run {
                extractedText = finalText
                photoStatus = "\(finalCount) photo(s) staged locally for \(session.nose)."
            }
        }
    }

    private func saveCapturedImage(_ image: UIImage) {
        guard let data = image.jpegData(compressionQuality: 0.9) else { return }
        let folder = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("TrainingData", isDirectory: true)
            .appendingPathComponent(session.nose, isDirectory: true)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let index = importedPhotoNames.count + 1
        let destination = folder.appendingPathComponent("camera-photo-\(index).jpg")
        try? data.write(to: destination, options: .atomic)
        importedPhotoNames.append("camera-photo-\(index)")
        photoStatus = "Camera photo staged locally for \(session.nose)."
    }

    var body: some View {
        Form {
            Section("AI TRAINING CENTER") {
                MVDLogo().frame(width: 72, height: 72)
                Text("ROOT: Application Support / TrainingData").font(.caption).foregroundStyle(.green)
                Text("Aircraft: \(session.nose) • \(session.aircraft?.model ?? "B777-300")")
            }
            Section("EDIT EXISTING DATA") { TextField("PASTE JSON FILENAME TO EDIT", text: .constant("")); Button("LOAD") { } }
            Section("PHOTO LABELING (MAX 10)") {
                if UIImagePickerController.isSourceTypeAvailable(.camera) {
                    Button { showCamera = true } label: {
                        Label("CAPTURE WITH CAMERA", systemImage: "camera")
                    }
                }
                PhotosPicker(selection: $selectedPhotos, maxSelectionCount: 10, matching: .images) {
                    Label("SELECT PHOTOS", systemImage: "photo.on.rectangle.angled")
                }
                .onChange(of: selectedPhotos) { newItems in importPhotos(newItems) }
                if importedPhotoNames.isEmpty {
                    Text("Photos remain local to this device in this MVD step.").font(.caption).foregroundStyle(.secondary)
                } else {
                    ForEach(importedPhotoNames, id: \.self) { name in
                        Text(name).font(.caption).foregroundStyle(.secondary)
                    }
                    Text(photoStatus).font(.caption).foregroundStyle(.green)
                    if !extractedText.isEmpty {
                        Text("AI EXTRACTED (LOCAL OCR): \(extractedText)")
                            .font(.caption)
                            .foregroundStyle(.blue)
                    }
                }
            }
            Section("SEAT / CMM LOCATOR") {
                let seats = MVDLocalSeatCatalog.seats(for: session.nose)
                if seats.isEmpty {
                    Text("Import PrivateFleet/seat-\(session.nose).json to show the complete seat list.")
                        .font(.caption).foregroundStyle(.secondary)
                } else {
                    Picker("Seat", selection: $selectedSeat) {
                        Text("Select seat").tag("")
                        ForEach(seats, id: \.self) { Text($0).tag($0) }
                    }
                    .pickerStyle(.menu)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            Section("MANUAL LINKS QUEUE") { TextField("PASTE BOEING LINK", text: .constant("")); HStack { TextField("ATA", text: .constant("")); TextField("SUB-ATA", text: .constant("")) }; Button("ADD TO QUEUE (+)") { } }
            Section("GENERAL INFORMATION") {
                TextField("PART NAME", text: $partName)
                HStack { TextField("FAULT CODE", text: $faultCode); TextField("PAGE #", text: $page) }
                HStack { TextField("EICAS MESSAGE", text: $eicas); TextField("LEVEL", text: $level) }
                TextField("DESCRIPTION / NOTES", text: $description, axis: .vertical).lineLimit(2...5)
            }
            Section("SAFETY CRITICAL ITEMS") {
                Toggle("RII", isOn: $rii); Toggle("LMP", isOn: $lmp); Toggle("ETOPS", isOn: $etops)
            }
            Button {
                store.saveTraining(MVDTrainingPayload(
                    aircraftNose: session.nose,
                    model: session.aircraft?.model ?? "N/A",
                    customerCode: session.aircraft?.customer ?? "DEMO",
                    manualType: "AMM",
                    ataChapter: faultCode.isEmpty ? "N/A" : faultCode,
                    partName: partName.isEmpty ? "Sanitized component" : partName,
                    faultCode: faultCode,
                    eicasMessage: eicas,
                    description: description.isEmpty ? "Local MVD training record" : description,
                    imageFiles: importedPhotoNames
                ))
                saved = true
            } label: { Label("SAVE ALL & COMPRESS DATA", systemImage: "externaldrive.badge.checkmark") }
            if saved { Text("Sanitized training record staged locally.").foregroundStyle(.green) }
        }
        .scrollContentBackground(.hidden)
        .background(MVDTheme.background.ignoresSafeArea())
        .sheet(isPresented: $showCamera) {
            CameraPicker { image in
                if let image { saveCapturedImage(image) }
                showCamera = false
            }
        }
    }
}

private struct ImageExtractionView: View {
    let image: UIImage
    let onAccept: (UIImage) -> Void
    let onCancel: () -> Void
    private var visionImage: UIImage { image.normalizedForVision() }
    @State private var selectedPoint: CGPoint?
    @State private var isProcessing = false
    @State private var extractionMessage = "Tap the piece you want to extract"

    var body: some View {
        NavigationStack {
            GeometryReader { proxy in
                ZStack {
                    Color.black
                    Image(uiImage: visionImage).resizable().scaledToFit()
                    if let selectedPoint {
                        Circle().fill(.cyan).frame(width: 22, height: 22)
                            .overlay(Circle().stroke(.white, lineWidth: 2))
                            .position(
                                x: displayedImageRect(in: proxy.size).minX + selectedPoint.x * displayedImageRect(in: proxy.size).width,
                                y: displayedImageRect(in: proxy.size).minY + selectedPoint.y * displayedImageRect(in: proxy.size).height
                            )
                    }
                    if isProcessing { ProgressView().tint(.white).scaleEffect(1.5) }
                }
                .contentShape(Rectangle())
                .gesture(DragGesture(minimumDistance: 0).onEnded { value in
                    guard !isProcessing else { return }
                    let imageRect = displayedImageRect(in: proxy.size)
                    guard imageRect.contains(value.location) else { return }
                    let point = CGPoint(
                        x: min(max((value.location.x - imageRect.minX) / imageRect.width, 0), 1),
                        y: min(max((value.location.y - imageRect.minY) / imageRect.height, 0), 1)
                    )
                    selectedPoint = point
                    extractionMessage = "Segmenting the tapped piece…"
                    segment(at: point)
                })
            }
            .navigationTitle("EXTRACT SILHOUETTE")
            .safeAreaInset(edge: .bottom) {
                VStack(spacing: 8) {
                    Text(extractionMessage).font(.caption).foregroundStyle(.white).multilineTextAlignment(.center)
                    Button {
                        if let selectedPoint { segment(at: selectedPoint) }
                    } label: { Label("RETRY EXTRACTION", systemImage: "arrow.clockwise") }
                    .buttonStyle(.borderedProminent).disabled(isProcessing || selectedPoint == nil)
                }.padding().background(.black.opacity(0.82))
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel", action: onCancel) }
            }
        }
    }

    private func segment(at point: CGPoint) {
        guard !isProcessing else { return }
        isProcessing = true
        extractionMessage = "Segmenting piece…"
        DispatchQueue.global(qos: .userInitiated).async {
            let extracted = autoreleasepool {
                MVDMobileSAM.shared.extract(visionImage, normalizedPoint: point)
            }
            DispatchQueue.main.async {
                isProcessing = false
                if let extracted {
                    extractionMessage = "Silhouette extracted on black background"
                    onAccept(extracted)
                } else {
                    extractionMessage = "Could not segment that point; tap the piece and retry"
                }
            }
        }
    }

    private func displayedImageRect(in size: CGSize) -> CGRect {
        let imageSize = visionImage.size
        guard imageSize.width > 0, imageSize.height > 0 else { return .zero }
        let scale = min(size.width / imageSize.width, size.height / imageSize.height)
        let displayed = CGSize(width: imageSize.width * scale, height: imageSize.height * scale)
        return CGRect(
            x: (size.width - displayed.width) / 2,
            y: (size.height - displayed.height) / 2,
            width: displayed.width,
            height: displayed.height
        )
    }
}

extension UIImage {
    /// Photos from the iPad can carry a camera orientation in metadata while the
    /// underlying CGImage remains unrotated. Render once with orientation .up so
    /// the visible tap coordinates and Vision coordinates use the same pixels.
    func normalizedForVision() -> UIImage {
        guard imageOrientation != .up else { return self }
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = scale
        return UIGraphicsImageRenderer(size: size, format: format).image { _ in
            draw(in: CGRect(origin: .zero, size: size))
        }
    }

    /// Bounds the temporary segmentation image to avoid memory spikes on iPad
    /// when the user retries several extractions in one session.
    func downsampled(maxDimension: CGFloat) -> UIImage {
        let longestSide = max(size.width, size.height)
        guard longestSide > maxDimension, longestSide > 0 else { return self }
        let factor = maxDimension / longestSide
        let targetSize = CGSize(width: max(1, size.width * factor), height: max(1, size.height * factor))
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = 1
        return UIGraphicsImageRenderer(size: targetSize, format: format).image { _ in
            draw(in: CGRect(origin: .zero, size: targetSize))
        }
    }
}

private enum MVDImageExtractor {
    static func extract(_ image: UIImage, normalizedPoint: CGPoint?) -> UIImage? {
        guard #available(iOS 17.0, *), let cgImage = image.cgImage else { return nil }
        let request = VNGenerateForegroundInstanceMaskRequest()
        let handler = VNImageRequestHandler(cgImage: cgImage, orientation: .up, options: [:])
        do {
            try handler.perform([request])
            guard let observation = request.results?.first as? VNInstanceMaskObservation else { return nil }
            let instances: IndexSet
            if let normalizedPoint {
                // Vision uses a bottom-left origin; the UI point uses a top-left origin.
                let visionPoint = CGPoint(x: normalizedPoint.x, y: 1 - normalizedPoint.y)
                let maskBuffer = observation.instanceMask
                let width = CVPixelBufferGetWidth(maskBuffer)
                let height = CVPixelBufferGetHeight(maskBuffer)
                let pixelX = min(max(Int(visionPoint.x * CGFloat(width)), 0), width - 1)
                let pixelY = min(max(Int(visionPoint.y * CGFloat(height)), 0), height - 1)
                CVPixelBufferLockBaseAddress(maskBuffer, .readOnly)
                defer { CVPixelBufferUnlockBaseAddress(maskBuffer, .readOnly) }
                guard let baseAddress = CVPixelBufferGetBaseAddress(maskBuffer) else { return nil }
                let bytesPerRow = CVPixelBufferGetBytesPerRow(maskBuffer)
                let pixels = baseAddress.assumingMemoryBound(to: UInt8.self)
                var selectedInstance: UInt8 = 0
                // A tap can land on an anti-aliased edge. Search a small neighborhood,
                // while still preferring the exact tapped pixel.
                for radius in 0...12 where selectedInstance == 0 {
                    for offsetY in -radius...radius where selectedInstance == 0 {
                        for offsetX in -radius...radius {
                            let x = pixelX + offsetX
                            let y = pixelY + offsetY
                            guard x >= 0, x < width, y >= 0, y < height else { continue }
                            let value = pixels[y * bytesPerRow + x]
                            if value > 0 {
                                selectedInstance = value
                                break
                            }
                        }
                    }
                }
                guard selectedInstance > 0 else { return nil }
                instances = IndexSet(integer: Int(selectedInstance))
            } else {
                instances = observation.allInstances
            }
            guard let mask = try? observation.generateScaledMaskForImage(forInstances: instances, from: handler) else { return nil }
            let source = CIImage(cgImage: cgImage)
            let maskImage = CIImage(cvPixelBuffer: mask)
            let background = CIImage(color: .black).cropped(to: source.extent)
            let output = source.applyingFilter("CIBlendWithMask", parameters: [
                kCIInputBackgroundImageKey: background,
                kCIInputMaskImageKey: maskImage
            ])
            let context = CIContext()
            guard let result = context.createCGImage(output, from: output.extent) else { return nil }
            return UIImage(cgImage: result, scale: image.scale, orientation: image.imageOrientation)
        } catch {
            return nil
        }
    }
}

private struct CameraPicker: UIViewControllerRepresentable {
    let onImage: (UIImage?) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(onImage: onImage) }

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()
        picker.sourceType = .camera
        picker.delegate = context.coordinator
        picker.allowsEditing = false
        return picker
    }

    func updateUIViewController(_ uiViewController: UIImagePickerController, context: Context) {}

    final class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        let onImage: (UIImage?) -> Void

        init(onImage: @escaping (UIImage?) -> Void) { self.onImage = onImage }

        func imagePickerController(_ picker: UIImagePickerController, didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey : Any]) {
            onImage(info[.originalImage] as? UIImage)
        }

        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) { onImage(nil) }
    }
}

private enum MVDLocalExtraction {
    static func text(from data: Data) async -> String {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else { return "" }

        return await withCheckedContinuation { continuation in
            let request = VNRecognizeTextRequest { request, _ in
                let observations = request.results as? [VNRecognizedTextObservation] ?? []
                let text = observations.compactMap { $0.topCandidates(1).first?.string }.joined(separator: " ")
                continuation.resume(returning: text)
            }
            request.recognitionLevel = .fast
            request.usesLanguageCorrection = false
            DispatchQueue.global(qos: .userInitiated).async {
                try? VNImageRequestHandler(cgImage: image, options: [:]).perform([request])
            }
        }
    }
}

private final class MVDLocalSpeech {
    static let shared = MVDLocalSpeech()
    private let synthesizer = AVSpeechSynthesizer()

    func speak(_ payload: MVDTrainingPayload) {
        synthesizer.stopSpeaking(at: .immediate)
        let text = "ATA \(payload.ataChapter). \(payload.partName). EICAS \(payload.eicasMessage). Fault code \(payload.faultCode)."
        let utterance = AVSpeechUtterance(string: text)
        utterance.rate = 0.48
        synthesizer.speak(utterance)
    }

    func stop() { synthesizer.stopSpeaking(at: .immediate) }
}

// MARK: - Audit

struct AuditView: View {
    let session: MVDSession
    @ObservedObject var store: MVDLocalStore
    @State private var client = "AA"

    var body: some View {
        List {
            Section {
                HStack { Text("AUDIT CHECKLIST").font(.headline.weight(.black)); Spacer(); Picker("Client", selection: $client) { Text("AA").tag("AA"); Text("DEMO").tag("DEMO") }.labelsHidden() }
            }
            Section("INDEX • PART NAME • DONE") {
                ForEach(store.audit) { item in
                    Button { store.toggleAudit(id: item.id) } label: {
                        HStack { Text(item.ucid).font(.caption.weight(.bold)).foregroundStyle(.purple); Text(item.title).font(.subheadline); Spacer(); Image(systemName: item.isDone ? "checkmark.square.fill" : "square").foregroundStyle(item.isDone ? .green : .secondary) }
                    }
                }
            }
            Section { Text("Selected aircraft: \(session.nose) • \(session.aircraft?.model ?? "B777-300")").font(.caption).foregroundStyle(.secondary) }
        }
        .scrollContentBackground(.hidden)
        .background(MVDTheme.background.ignoresSafeArea())
    }
}

private extension View {
    func card() -> some View { self.padding(14).background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 12)) }
    func sectionTitle() -> some View { self.font(.caption.weight(.bold)).foregroundStyle(.secondary) }
}

private enum MVDTheme {
    /// Dark graphite/metal treatment matching the Android v12.2 visual language.
    static let background = LinearGradient(
        colors: [
            Color(red: 0.19, green: 0.21, blue: 0.23),
            Color(red: 0.10, green: 0.12, blue: 0.14),
            Color(red: 0.16, green: 0.17, blue: 0.18),
            Color(red: 0.07, green: 0.08, blue: 0.09)
        ],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )
}

#Preview { ContentView() }

