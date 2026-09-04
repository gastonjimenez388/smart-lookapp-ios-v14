import SwiftUI
import PhotosUI
import Foundation
import UIKit
import Vision
import ImageIO
import AVFoundation

// MARK: - Sanitized MVD session

struct MVDSampleAircraft: Identifiable {
    let id = UUID()
    let nose: String
    let model: String
    let customer: String
}

private let sampleFleet = [
    MVDSampleAircraft(nose: "7LA", model: "B777-300", customer: "AA"),
    MVDSampleAircraft(nose: "7LB", model: "B777-300", customer: "AA"),
    MVDSampleAircraft(nose: "7AA", model: "B777-200", customer: "AA"),
    MVDSampleAircraft(nose: "7AS", model: "B777-200", customer: "AA"),
    MVDSampleAircraft(nose: "7AJ", model: "B777-200", customer: "AA"),
    MVDSampleAircraft(nose: "2001", model: "B777-200", customer: "UA")
] + [
    "7AD", "7AE", "7AM", "AN", "AS", "AV", "7AN", "7AV", "7BD", "7BG",
    "7BK", "7BL", "7BN", "7BR", "7BS", "7BU", "7BV", "7BW", "7BY", "7CC",
    "7AB", "7AC", "7AF", "7AG", "7AH", "7AK", "7AL", "7AP", "7AR", "7AT",
    "7AU", "7AW", "7AX", "7AY", "7BA", "7BB", "7BC", "7BE", "7BF", "7BH",
    "7BJ", "7BM", "7BP", "7BT", "BX", "7BX", "7CA", "7CB"
].map { MVDSampleAircraft(nose: $0, model: "B777-200", customer: "AA") } + [
    "7LC", "7LD", "7LE", "7LF", "7LG", "7LH", "7LJ", "7LK", "7LL", "7LM",
    "7LN", "7LP", "7LR", "7LS", "7LT", "7LU", "7LV", "7LW"
].map { MVDSampleAircraft(nose: $0, model: "B777-300", customer: "AA") }

struct MVDSession {
    var employeeID = "224170"
    var station = "CLT"
    var role = "MOC"
    var nose = "7LA"
    var aircraft: MVDSampleAircraft? { sampleFleet.first { $0.nose == nose } }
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
                if UIImage(named: "SmartLookAppLogo") != nil {
                    Image("SmartLookAppLogo")
                        .resizable()
                        .scaledToFit()
                        .frame(maxWidth: 280, maxHeight: 90)
                        .padding(.top, 28)
                } else {
                    Image(systemName: "airplane.circle.fill")
                        .font(.system(size: 82))
                        .foregroundStyle(.blue)
                        .padding(.top, 28)
                }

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
                        guard sampleFleet.contains(where: { $0.nose == cleanNose }) else {
                            error = "Nose not found in the sanitized MVD fleet."
                            return
                        }
                        onLogin(MVDSession(employeeID: employeeID, station: station, role: "MOC", nose: cleanNose))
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
        .background(Color(red: 0.05, green: 0.07, blue: 0.09).ignoresSafeArea())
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
        .background(Color(red: 0.05, green: 0.07, blue: 0.09))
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
        .background(Color.appBackground)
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
    @State private var resultShown = false
    @State private var results: [MVDTrainingPayload] = []
    @State private var showCmmLocation = false
    @State private var locationSelection: MVDLocationSelection?
    @State private var selectedPhotos: [PhotosPickerItem] = []
    @State private var sourceImages: [UIImage] = []
    @State private var extractedImages: [MVDExtractedTrainingImage] = []
    @State private var showCamera = false
    @State private var showAppLibrary = false
    @State private var showImageExtractor = false
    @State private var imageStatus = "READY TO SCAN"
    @State private var ocrText = ""
    @State private var isOcrRunning = false
    @State private var resultIndex = 0
    private let manuals = ["AMM", "AIPC", "FIM", "WDM", "SRM", "MEL", "CMM", "IFE", "AADR"]

    private var sourceImage: UIImage? { sourceImages.first }
    private var extractedImage: UIImage? { extractedImages.first?.image }

    private func importSearchPhotos(_ items: [PhotosPickerItem]) {
        let limited = Array(items.prefix(10))
        sourceImages = []
        extractedImages = []
        ocrText = ""
        imageStatus = "LOADING PHOTO LIBRARY…"

        Task {
            var loaded: [UIImage] = []
            for item in limited {
                if let data = try? await item.loadTransferable(type: Data.self),
                   let image = UIImage(data: data) {
                    loaded.append(MVDTouchImageExtractor.prepare(image))
                }
            }
            await MainActor.run {
                sourceImages = loaded
                imageStatus = loaded.isEmpty
                    ? "NO READABLE PHOTO WAS LOADED"
                    : "\(loaded.count) PHOTO(S) READY — TAP EXTRACT"
                if !loaded.isEmpty { showImageExtractor = true }
            }
        }
    }

    private func stageCameraImage(_ image: UIImage) {
        sourceImages = [MVDTouchImageExtractor.prepare(image)]
        extractedImages = []
        ocrText = ""
        imageStatus = "CAMERA PHOTO READY — TAP EXTRACT"
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 250_000_000)
            showImageExtractor = true
        }
    }

    private func runOCR(on image: UIImage) {
        guard let data = image.jpegData(compressionQuality: 0.9), !isOcrRunning else { return }
        isOcrRunning = true
        imageStatus = "READING IMAGE TEXT LOCALLY…"
        Task {
            let text = await MVDLocalExtraction.text(from: data)
            await MainActor.run {
                ocrText = text
                isOcrRunning = false
                imageStatus = text.isEmpty ? "IMAGE READY — NO OCR TEXT FOUND" : "OCR TEXT READY"
            }
        }
    }

    private func searchText() {
        results = store.search(eicas: eicas, fim: fim, maint: maint, manual: manual)
        resultIndex = 0
        resultShown = true
    }

    private func searchByImage() {
        guard !isOcrRunning else { return }
        if !ocrText.isEmpty {
            results = store.search(eicas: ocrText, fim: "", maint: "", manual: manual)
            resultIndex = 0
            resultShown = true
            imageStatus = results.isEmpty ? "NO IMAGE MATCHES" : "IMAGE MATCH FOUND"
            return
        }

        guard let image = extractedImage ?? sourceImage,
              let data = image.jpegData(compressionQuality: 0.9) else { return }
        isOcrRunning = true
        imageStatus = "READING IMAGE TEXT LOCALLY…"
        Task {
            let text = await MVDLocalExtraction.text(from: data)
            await MainActor.run {
                ocrText = text
                results = store.search(eicas: text, fim: "", maint: "", manual: manual)
                resultIndex = 0
                resultShown = true
                isOcrRunning = false
                imageStatus = results.isEmpty ? "NO IMAGE MATCHES" : "IMAGE MATCH FOUND"
            }
        }
    }

    private func startNewTask() {
        eicas = ""
        fim = ""
        maint = ""
        selectedPhotos = []
        sourceImages = []
        extractedImages = []
        ocrText = ""
        imageStatus = "READY TO SCAN"
        isOcrRunning = false
        results = []
        resultIndex = 0
        resultShown = false
        locationSelection = nil
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Text("VISUAL INTELLIGENCE SEARCH").font(.title3.weight(.black))
                Text("Aircraft: \(session.nose) • \(session.aircraft?.model ?? "B777-300")").foregroundStyle(.secondary)

                // The previous IPA exposed the context image and the selected
                // component directly in Search. Keep both stages visible so a
                // technician can confirm the exact region before searching.
                SearchImagePreview(source: sourceImage, extracted: extractedImage)

                HStack(spacing: 8) {
                    if UIImagePickerController.isSourceTypeAvailable(.camera) {
                        Button { showCamera = true } label: {
                            Label("CAM", systemImage: "camera.fill")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.bordered)
                    }

                    PhotosPicker(selection: $selectedPhotos, maxSelectionCount: 10, matching: .images) {
                        Label("GAL", systemImage: "photo.on.rectangle.angled")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)

                    Button { showAppLibrary = true } label: {
                        Label("LOCAL", systemImage: "folder")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                    .accessibilityLabel("APP LOCAL GALLERY")

                    Button {
                        showImageExtractor = true
                    } label: {
                        Label("EXTRACT", systemImage: "wand.and.stars")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                    .tint(.purple)
                    .disabled(sourceImages.isEmpty)
                }
                Text(imageStatus)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(sourceImages.isEmpty ? Color.secondary : Color.green)

                Button {
                    showCmmLocation = true
                } label: {
                    Label("CMM LOCATION", systemImage: "mappin.and.ellipse")
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .buttonStyle(.bordered)
                if let locationSelection {
                    CmmSelectionSummary(selection: locationSelection)
                }
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack {
                        ForEach(manuals, id: \.self) { item in
                            Button(item) {
                                manual = item
                                if item == "CMM" { showCmmLocation = true }
                            }
                            .buttonStyle(.borderedProminent)
                            .tint(manual == item ? .blue : .gray)
                        }
                    }
                }

                SearchInputRow(title: "EICAS MESSAGE", text: $eicas, action: searchText)
                SearchInputRow(title: "FIM CODE (XX-XX-XX)", text: $fim, action: searchText)
                SearchInputRow(title: "MAINT MSG (XX-XXXX)", text: $maint, action: searchText)

                if sourceImage != nil || !ocrText.isEmpty || isOcrRunning {
                    HStack(spacing: 8) {
                        Image(systemName: "text.viewfinder").foregroundStyle(.secondary)
                        Text(isOcrRunning ? "OCR: READING IMAGE…" : (ocrText.isEmpty ? "OCR: SEARCH BY IMAGE / PHOTO" : "OCR: \(ocrText)"))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(2)
                        Spacer()
                        Button("GO") { searchByImage() }
                            .buttonStyle(.borderedProminent)
                            .disabled(isOcrRunning)
                    }
                }

                HStack(spacing: 8) {
                    Button { startNewTask() } label: {
                        Label("NEW TASK", systemImage: "xmark.circle")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                    .tint(.yellow)

                    Button { searchText() } label: {
                        Label("SEARCH", systemImage: "magnifyingglass")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                }

                if resultShown {
                    if !results.isEmpty {
                        if results.count > 1 {
                            HStack {
                                Button("PREVIOUS") { resultIndex = max(0, resultIndex - 1) }
                                    .disabled(resultIndex == 0)
                                Spacer()
                                Text("RESULT \(resultIndex + 1) / \(results.count)").font(.caption.weight(.bold))
                                Spacer()
                                Button("NEXT") { resultIndex = min(results.count - 1, resultIndex + 1) }
                                    .disabled(resultIndex == results.count - 1)
                            }
                        }
                        SearchResult(payload: results[resultIndex], manual: manual, eicas: eicas, fim: fim, maint: maint)
                    } else {
                        Text("NO LOCAL MATCHES").font(.headline).foregroundStyle(.secondary).card()
                    }
                }
            }
            .padding(16)
        }
        .background(Color.appBackground)
        .sheet(isPresented: $showCmmLocation) {
            CmmLocationSheet(
                aircraftModel: session.aircraft?.model ?? "B777-300",
                nose: session.nose
            ) { selection in
                locationSelection = selection
            }
        }
        .sheet(isPresented: $showCamera) {
            CameraPicker { image in
                showCamera = false
                if let image { stageCameraImage(image) }
            }
        }
        .sheet(isPresented: $showAppLibrary) {
            AppLibraryPicker { image, name in
                sourceImages = [MVDTouchImageExtractor.prepare(image)]
                extractedImages = []
                selectedPhotos = []
                ocrText = ""
                imageStatus = "APP LOCAL IMAGE READY — TAP EXTRACT (\(name))"
                showAppLibrary = false
            }
        }
        .sheet(isPresented: $showImageExtractor) {
            MVDImageExtractionSheet(images: sourceImages) { extracted in
                extractedImages = extracted
                if let image = extracted.first?.image {
                    imageStatus = "AI EXTRACTED — IMAGE READY FOR SEARCH"
                    runOCR(on: image)
                }
            }
        }
        .onChange(of: selectedPhotos) { newItems in
            importSearchPhotos(newItems)
        }
    }
}

private struct SearchImagePreview: View {
    let source: UIImage?
    let extracted: UIImage?

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 10) {
                if let source {
                    SearchImageCard(image: source, title: "CONTEXT", accent: .gray)
                }
                if let extracted {
                    SearchImageCard(image: extracted, title: "AI EXTRACTED", accent: .blue)
                }
                if source == nil && extracted == nil {
                    ZStack {
                        RoundedRectangle(cornerRadius: 12).fill(Color.black)
                        Image(systemName: "photo.badge.plus").font(.system(size: 42)).foregroundStyle(.secondary)
                    }
                    .frame(width: 280, height: 190)
                    .overlay(RoundedRectangle(cornerRadius: 12).stroke(.white.opacity(0.12)))
                }
            }
        }
        .frame(height: 190)
    }
}

private struct SearchImageCard: View {
    let image: UIImage
    let title: String
    let accent: Color

    var body: some View {
        ZStack(alignment: .topLeading) {
            Color.black
            Image(uiImage: image)
                .resizable()
                .scaledToFit()
                .frame(width: 280, height: 190)
            Text(title)
                .font(.caption2.weight(.black))
                .foregroundStyle(.white)
                .padding(.horizontal, 8)
                .padding(.vertical, 5)
                .background(.black.opacity(0.75), in: RoundedRectangle(cornerRadius: 5))
                .padding(8)
        }
        .frame(width: 280, height: 190)
        .clipShape(RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(accent, lineWidth: 1))
    }
}

private struct SearchInputRow: View {
    let title: String
    @Binding var text: String
    let action: () -> Void

    var body: some View {
        HStack(spacing: 8) {
            TextField(title, text: $text)
                .textFieldStyle(.roundedBorder)
                .textInputAutocapitalization(.characters)
            Button("GO", action: action)
                .buttonStyle(.borderedProminent)
                .disabled(text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        }
    }
}


struct SearchResult: View {
    let payload: MVDTrainingPayload
    let manual: String
    let eicas: String
    let fim: String
    let maint: String
    @State private var isSpeaking = false
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("AI EXTRACTED", systemImage: "sparkles").font(.caption.weight(.bold)).foregroundStyle(.purple)
            Text("ATA \(payload.ataChapter)").font(.title2.weight(.black))
            Text(payload.partName).font(.headline).foregroundStyle(.blue)
            Text("Manual: \(payload.manualType) • EICAS: \(payload.eicasMessage.isEmpty ? "—" : payload.eicasMessage)")
            Text("FIM: \(payload.faultCode.isEmpty ? "—" : payload.faultCode) • MAINT: \(payload.matMessage.isEmpty ? "—" : payload.matMessage)").foregroundStyle(.secondary)
            Link(destination: URL(string: "https://example.com/sanitized-boeing-link")!) { Label("OPEN DOCUMENT LINK", systemImage: "link") }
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
    @State private var saved = false
    @State private var selectedPhotos: [PhotosPickerItem] = []
    @State private var importedPhotoNames: [String] = []
    @State private var pendingTrainingImages: [UIImage] = []
    @State private var photoStatus = ""
    @State private var extractedText = ""
    @State private var showCamera = false
    @State private var showImageExtractor = false
    @State private var showCmmLocation = false
    @State private var locationSelection: MVDLocationSelection?

    private func importPhotos(_ items: [PhotosPickerItem]) {
        let limited = Array(items.prefix(10))
        importedPhotoNames = []
        pendingTrainingImages = []
        extractedText = ""
        photoStatus = "Loading photos for touch extraction…"
        Task {
            var loadedImages: [UIImage] = []
            for item in limited {
                if let data = try? await item.loadTransferable(type: Data.self) {
                    if let image = UIImage(data: data) {
                        // Match Android v12.2: normalize orientation and cap the
                        // working bitmap at 1024 px before mapping the touch.
                        loadedImages.append(MVDTouchImageExtractor.prepare(image))
                    }
                }
            }
            await MainActor.run {
                pendingTrainingImages = loadedImages
                photoStatus = loadedImages.isEmpty
                    ? "No readable photos were loaded."
                    : "\(loadedImages.count) photo(s) ready. Tap EXTRACT FROM TOUCH."
                if !loadedImages.isEmpty {
                    showImageExtractor = true
                }
            }
        }
    }

    private func stageCapturedImage(_ image: UIImage) {
        pendingTrainingImages = [MVDTouchImageExtractor.prepare(image)]
        importedPhotoNames = []
        extractedText = ""
        photoStatus = "Camera photo ready. Tap EXTRACT FROM TOUCH."
    }

    private func saveExtractedImages(_ results: [MVDExtractedTrainingImage]) {
        guard !results.isEmpty else { return }
        let folder = MVDTrainingPaths.aircraftFolder(
            model: session.aircraft?.model ?? "N/A",
            customer: session.aircraft?.customer ?? "DEMO",
            nose: session.nose
        )
        photoStatus = "Saving selected image regions…"

        Task {
            try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            var names: [String] = []
            var extractedParts: [String] = []

            for result in results.sorted(by: { $0.sourceIndex < $1.sourceIndex }) {
                guard let data = result.image.jpegData(compressionQuality: 0.9) else { continue }
                let name = "extracted-photo-\(result.sourceIndex + 1).jpg"
                let destination = folder.appendingPathComponent(name)
                try? data.write(to: destination, options: .atomic)
                names.append(name)

                let text = await MVDLocalExtraction.text(from: data)
                if !text.isEmpty { extractedParts.append(text) }
            }

            await MainActor.run {
                importedPhotoNames = names
                pendingTrainingImages = []
                extractedText = extractedParts.joined(separator: " ")
                photoStatus = "\(names.count) extracted region(s) staged locally for \(session.nose)."
            }
        }
    }

    var body: some View {
        Form {
            Section("AI TRAINING CENTER") { Text("ROOT: Application Support / TrainingData").font(.caption).foregroundStyle(.green); Text("Aircraft: \(session.nose) • \(session.aircraft?.model ?? "B777-300")") }
            Section("CMM LOCATION") {
                Button {
                    showCmmLocation = true
                } label: {
                    Label("SELECT SEAT / GALLEY / LAVATORY / CREW STATION / STOWAGE BIN", systemImage: "mappin.and.ellipse")
                }
                if let locationSelection {
                    CmmSelectionSummary(selection: locationSelection)
                }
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
                    if !extractedText.isEmpty {
                        Text("AI EXTRACTED (LOCAL OCR): \(extractedText)")
                            .font(.caption)
                            .foregroundStyle(.blue)
                    }
                }
                if !photoStatus.isEmpty {
                    Text(photoStatus).font(.caption).foregroundStyle(.green)
                }
                if !pendingTrainingImages.isEmpty {
                    Button {
                        showImageExtractor = true
                    } label: {
                        Label("EXTRACT FROM TOUCH", systemImage: "scope")
                    }
                    Text("The original photo is not used for OCR; only the region selected by touch is staged.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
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
                    imageFiles: importedPhotoNames,
                    locationDomain: locationSelection?.domain.rawValue ?? "",
                    componentLocation: locationSelection?.location ?? "",
                    cmmNumbers: locationSelection?.cmmNumbers ?? []
                ))
                saved = true
            } label: { Label("SAVE ALL & COMPRESS DATA", systemImage: "externaldrive.badge.checkmark") }
            if saved { Text("Sanitized training record staged locally.").foregroundStyle(.green) }
        }
        .scrollContentBackground(.hidden)
        .background(Color.appBackground)
        .sheet(isPresented: $showCamera) {
            CameraPicker { image in
                if let image { stageCapturedImage(image) }
                showCamera = false
                if image != nil {
                    // Let the camera sheet finish dismissing before opening the
                    // same touch-extraction sheet used by PhotosPicker.
                    Task { @MainActor in
                        try? await Task.sleep(nanoseconds: 250_000_000)
                        showImageExtractor = true
                    }
                }
            }
        }
        .sheet(isPresented: $showCmmLocation) {
            CmmLocationSheet(
                aircraftModel: session.aircraft?.model ?? "B777-300",
                nose: session.nose
            ) { selection in
                locationSelection = selection
            }
        }
        .sheet(isPresented: $showImageExtractor) {
            MVDImageExtractionSheet(images: pendingTrainingImages) { results in
                saveExtractedImages(results)
            }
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
                        Image(systemName: "photo.on.rectangle.angled")
                            .font(.largeTitle)
                        Text("No images in SmartLookApp")
                            .font(.headline)
                        Text("Copy JPG or PNG aircraft images into SmartLookApp Documents using Apple Devices or the Files app.")
                            .font(.caption)
                            .multilineTextAlignment(.center)
                            .foregroundStyle(.secondary)
                    }
                    .padding()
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
                                            Image(uiImage: image)
                                                .resizable()
                                                .scaledToFill()
                                                .frame(height: 105)
                                                .clipped()
                                                .cornerRadius(8)
                                        } else {
                                            Color.gray
                                                .frame(height: 105)
                                                .cornerRadius(8)
                                        }
                                        Text(file.lastPathComponent)
                                            .font(.caption2)
                                            .lineLimit(2)
                                    }
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding()
                    }
                }
            }
            .navigationTitle("SmartLookApp Library")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { dismiss() }
                }
            }
        }
        .onAppear { files = appImageFiles() }
    }

    private func appImageFiles() -> [URL] {
        let fileManager = FileManager.default
        let roots = [
            fileManager.urls(for: .documentDirectory, in: .userDomainMask)[0],
            fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        ]
        let urls = roots.flatMap { root in
            (fileManager.enumerator(
                at: root,
                includingPropertiesForKeys: [.isRegularFileKey],
                options: [.skipsHiddenFiles]
            )?.compactMap { $0 as? URL }) ?? []
        }
        let imageExtensions = Set(["jpg", "jpeg", "png", "heic"])
        let unique = Dictionary(uniqueKeysWithValues: urls.compactMap { url -> (String, URL)? in
            guard imageExtensions.contains(url.pathExtension.lowercased()) else { return nil }
            let key = url.standardizedFileURL.path
            return (key, url)
        })
        return unique.values.sorted {
            $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending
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
        .background(Color.appBackground)
    }
}

private extension View {
    func card() -> some View { self.padding(14).background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 12)) }
    func sectionTitle() -> some View { self.font(.caption.weight(.bold)).foregroundStyle(.secondary) }
}

private extension Color {
    static let appBackground = Color(red: 0.05, green: 0.07, blue: 0.09)
}

#Preview { ContentView() }
