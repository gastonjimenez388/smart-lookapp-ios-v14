import SwiftUI

struct ContentView: View {
    var body: some View {
        NavigationStack {
            VStack(spacing: 16) {
                Image(systemName: "checkmark.shield")
                    .font(.system(size: 56))
                    .foregroundStyle(.tint)

                Text("SmartLookApp iOS")
                    .font(.title2.weight(.semibold))

                Text("Sanitized pipeline validation build")
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)

                Label("No operational data loaded", systemImage: "lock.fill")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            .padding()
            .navigationTitle("MVD")
        }
    }
}

#Preview {
    ContentView()
}
