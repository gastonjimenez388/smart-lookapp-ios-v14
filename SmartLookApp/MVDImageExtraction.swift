import UIKit

/// Memory-only reel item. Extraction itself is implemented exclusively by
/// the V12.7-compatible VisionExtractionView in ContentView.swift.
struct MVDExtractedTrainingImage: Identifiable {
    let id = UUID()
    let sourceIndex: Int
    let image: UIImage
}
