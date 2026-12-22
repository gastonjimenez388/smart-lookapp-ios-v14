import UIKit

/// Memory-only reel item. CE/PE use the V12.7-compatible silhouette view;
/// LE training can instead keep a rectangular assembly crop.
struct MVDExtractedTrainingImage: Identifiable {
    let id = UUID()
    let sourceIndex: Int
    let image: UIImage
}
