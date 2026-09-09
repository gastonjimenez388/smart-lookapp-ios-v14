import SwiftUI
import UIKit
import Foundation


/// One isolated component produced by the Mobile-SAM touch extraction flow.
struct MVDExtractedTrainingImage: Identifiable {
    let id = UUID()
    let sourceIndex: Int
    let image: UIImage
}


/// Image preparation shared by the iOS training UI.
enum MVDTouchImageExtractor {
    static let androidSafeBitmapSize: CGFloat = 1024
    private static let androidCropHalfWidth: CGFloat = 0.35
    private static let androidCropHalfHeight: CGFloat = 0.35


    static func prepare(_ image: UIImage) -> UIImage {
        let normalized = normalizedImage(image)
        let pixelWidth = CGFloat(normalized.cgImage?.width ?? Int(normalized.size.width))
        let pixelHeight = CGFloat(normalized.cgImage?.height ?? Int(normalized.size.height))
        let scale = min(
            1,
            min(
                androidSafeBitmapSize / max(pixelWidth, 1),
                androidSafeBitmapSize / max(pixelHeight, 1)
            )
        )
        guard scale < 1 else { return normalized }
        return rendered(normalized, pixelSize: CGSize(width: pixelWidth * scale, height: pixelHeight * scale))
    }


    static func extractComponentAroundTouch(_ image: UIImage, pixelPoint: CGPoint) async -> UIImage? {
        let source = normalizedImage(image)
        return await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                let isolated = MVDMobileSAM.shared.extract(source, normalizedPoint: pixelPoint)
                continuation.resume(returning: isolated)
            }
        }
    }


    static func cropAroundTouch(_ image: UIImage, pixelPoint: CGPoint) -> UIImage? {
        let source = normalizedImage(image)
        guard let cgImage = source.cgImage else { return nil }
        let bounds = CGRect(x: 0, y: 0, width: cgImage.width, height: cgImage.height)
        let cropRect = cropRectAroundTouch(source, pixelPoint: pixelPoint).intersection(bounds).integral
        guard cropRect.width > 0, cropRect.height > 0, let cropped = cgImage.cropping(to: cropRect) else {
            return nil
        }
        return UIImage(cgImage: cropped, scale: 1, orientation: .up)
    }


    static func cropRectAroundTouch(_ image: UIImage, pixelPoint: CGPoint) -> CGRect {
        let size = pixelSize(of: image)
        let width = max(Int(size.width.rounded()), 1)
        let height = max(Int(size.height.rounded()), 1)
        let centerX = Int(pixelPoint.x.rounded()).clamped(to: 0...(width - 1))
        let centerY = Int(pixelPoint.y.rounded()).clamped(to: 0...(height - 1))
        let halfWidth = max(1, Int(CGFloat(width) * androidCropHalfWidth))
        let halfHeight = max(1, Int(CGFloat(height) * androidCropHalfHeight))
        let left = max(centerX - halfWidth, 0)
