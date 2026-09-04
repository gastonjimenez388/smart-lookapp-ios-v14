import SwiftUI
import UIKit
import Foundation

/// One isolated component produced by the Mobile-SAM touch extraction flow.
struct MVDExtractedTrainingImage: Identifiable {
    let id = UUID()
    let sourceIndex: Int
    let image: UIImage
}

/// Image preparation and coordinate conversion shared by the iOS training UI.
/// The math intentionally mirrors Android v12.2's ContentScale.Fit path:
/// remove pan, remove centered zoom, remove letterboxing, then map to bitmap.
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

    static func normalized(_ image: UIImage) -> UIImage {
        normalizedImage(image)
    }

    static func fitGeometry(image: UIImage, containerSize: CGSize) -> MVDImageFitGeometry {
        MVDImageFitGeometry(
            imageSize: pixelSize(of: image),
            containerSize: containerSize
        )
    }

    static func extractComponentAroundTouch(_ image: UIImage, pixelPoint: CGPoint) async -> UIImage? {
        let source = normalizedImage(image)
        guard let cgImage = source.cgImage else { return nil }

        let width = max(CGFloat(cgImage.width - 1), 1)
        let height = max(CGFloat(cgImage.height - 1), 1)
        let normalizedPoint = CGPoint(
            x: pixelPoint.x.clamped(to: 0...width) / width,
            y: pixelPoint.y.clamped(to: 0...height) / height
        )

        // Use the same promptable Mobile-SAM encoder/decoder as Android v12.2.
        // The normalized point comes from the exact displayed-image geometry.
        return await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                let isolated = MVDMobileSAM.shared.extract(
                    source,
                    normalizedPoint: normalizedPoint
                )
                continuation.resume(returning: isolated)
            }
        }
    }

    /// Returns the immediate fixed-box fallback shown while Mobile-SAM is running.
    /// If inference fails, this image remains available instead of leaving the result empty.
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
        let top = max(centerY - halfHeight, 0)
        let right = min(centerX + halfWidth, width)
        let bottom = min(centerY + halfHeight, height)
        return CGRect(x: left, y: top, width: max(right - left, 1), height: max(bottom - top, 1))
    }

    private static func pixelSize(of image: UIImage) -> CGSize {
        if let cgImage = image.cgImage {
            return CGSize(width: cgImage.width, height: cgImage.height)
        }
        return CGSize(width: image.size.width * image.scale, height: image.size.height * image.scale)
    }

    private static func normalizedImage(_ image: UIImage) -> UIImage {
        let alreadyNormalized = image.imageOrientation == .up && image.scale == 1
        if alreadyNormalized { return image }
        let orientedSize = CGSize(
            width: max(image.size.width * image.scale, 1),
            height: max(image.size.height * image.scale, 1)
        )
        return rendered(image, pixelSize: orientedSize)
    }

    private static func rendered(_ image: UIImage, pixelSize: CGSize) -> UIImage {
        var format = UIGraphicsImageRendererFormat.default()
        format.scale = 1
        format.opaque = true
        let renderer = UIGraphicsImageRenderer(size: pixelSize, format: format)
        return renderer.image { _ in
            image.draw(in: CGRect(origin: .zero, size: pixelSize))
        }
    }
}

struct MVDImageFitGeometry {
    let imageSize: CGSize
    let containerSize: CGSize

    var scale: CGFloat {
        guard imageSize.width > 0, imageSize.height > 0,
              containerSize.width > 0, containerSize.height > 0 else { return 1 }
        return min(containerSize.width / imageSize.width, containerSize.height / imageSize.height)
    }

    var displayedSize: CGSize {
        CGSize(width: imageSize.width * scale, height: imageSize.height * scale)
    }

    var imageRect: CGRect {
        CGRect(
            x: (containerSize.width - displayedSize.width) / 2,
            y: (containerSize.height - displayedSize.height) / 2,
            width: displayedSize.width,
            height: displayedSize.height
        )
    }

    func pixelPoint(
        for location: CGPoint,
        zoomScale: CGFloat,
        pan: CGSize
    ) -> CGPoint {
        // Undo offset then zoom (anchor = container center, matching scaleEffect + offset).
        let center = CGPoint(x: containerSize.width / 2, y: containerSize.height / 2)
        let safeZoom = max(zoomScale, 0.0001)
        let unzoomed = CGPoint(
            x: center.x + (location.x - pan.width - center.x) / safeZoom,
            y: center.y + (location.y - pan.height - center.y) / safeZoom
        )
        let imageX = unzoomed.x - imageRect.minX
        let imageY = unzoomed.y - imageRect.minY
        let px = (imageX / max(imageRect.width, 1)) * imageSize.width
        let py = (imageY / max(imageRect.height, 1)) * imageSize.height
        return CGPoint(
            x: px.clamped(to: 0...max(imageSize.width - 1, 0)),
            y: py.clamped(to: 0...max(imageSize.height - 1, 0))
        )
    }

    func displayRect(
        for pixelRect: CGRect,
        zoomScale: CGFloat,
        pan: CGSize
    ) -> CGRect {
        let base = CGRect(
            x: imageRect.minX + pixelRect.minX / max(imageSize.width, 1) * imageRect.width,
            y: imageRect.minY + pixelRect.minY / max(imageSize.height, 1) * imageRect.height,
            width: pixelRect.width / max(imageSize.width, 1) * imageRect.width,
            height: pixelRect.height / max(imageSize.height, 1) * imageRect.height
        )
        let center = CGPoint(x: containerSize.width / 2, y: containerSize.height / 2)
        return CGRect(
            x: center.x + (base.minX - center.x) * zoomScale + pan.width,
            y: center.y + (base.minY - center.y) * zoomScale + pan.height,
            width: base.width * zoomScale,
            height: base.height * zoomScale
        )
    }

    func clampedPan(_ pan: CGSize, zoomScale: CGFloat) -> CGSize {
        let maxX = max((displayedSize.width * zoomScale - displayedSize.width) / 2, 0)
        let maxY = max((displayedSize.height * zoomScale - displayedSize.height) / 2, 0)
        return CGSize(
            width: pan.width.clamped(to: -maxX...maxX),
            height: pan.height.clamped(to: -maxY...maxY)
        )
    }
}

/// Full-screen touch extraction sheet used by the training flow.
/// A crop is generated only after the user taps the component in the image.
struct MVDImageExtractionSheet: View {
    let images: [UIImage]
    let onFinish: ([MVDExtractedTrainingImage]) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var activeIndex = 0
    @State private var extractedImages: [Int: UIImage] = [:]
    @State private var selectedPixelPoint: CGPoint?
    @State private var zoomScale: CGFloat = 1
    @State private var baseZoom: CGFloat = 1
    @State private var pan: CGSize = .zero
    @State private var committedPan: CGSize = .zero
    @State private var isSegmenting = false
    @State private var extractionRequestID = UUID()

    private let maxZoom: CGFloat = 12

    var body: some View {
        NavigationStack {
            VStack(spacing: 12) {
                Text("TOCÁ EL COMPONENTE QUE QUERÉS EXTRAER")
                    .font(.headline.weight(.bold))
                    .foregroundStyle(.blue)
                    .multilineTextAlignment(.center)

                Text("La coordenada se convierte sobre la imagen real, respetando Fit, zoom y desplazamiento.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)

                GeometryReader { geometry in
                    let image = MVDTouchImageExtractor.prepare(images[activeIndex])
                    let fit = MVDTouchImageExtractor.fitGeometry(
                        image: image,
                        containerSize: geometry.size
                    )

                    ZStack {
                        Color.black

                        // Centered Fit image; scale + pan around container center.
                        Image(uiImage: image)
                            .resizable()
                            .scaledToFit()
                            .frame(width: fit.displayedSize.width, height: fit.displayedSize.height)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                            .scaleEffect(zoomScale)
                            .offset(pan)

                        if let selectedPixelPoint {
                            let markerRect = fit.displayRect(
                                for: CGRect(
                                    x: selectedPixelPoint.x,
                                    y: selectedPixelPoint.y,
                                    width: 0,
                                    height: 0
                                ),
                                zoomScale: zoomScale,
                                pan: pan
                            )
                            Circle()
                                .stroke(Color.cyan, lineWidth: 2)
                                .frame(width: 28, height: 28)
                                .position(x: markerRect.midX, y: markerRect.midY)
                        }

                        if isSegmenting {
                            ProgressView("SEGMENTANDO CON IA…")
                                .tint(.blue)
                                .padding(12)
                                .background(.ultraThinMaterial)
                                .clipShape(RoundedRectangle(cornerRadius: 10))
                                .allowsHitTesting(false)
                        }
                    }
                    .clipShape(RoundedRectangle(cornerRadius: 12))
                    .contentShape(Rectangle())
                    .simultaneousGesture(
                        SpatialTapGesture().onEnded { value in
                            guard !isSegmenting else { return }
                            let pixelPoint = fit.pixelPoint(
                                for: value.location,
                                zoomScale: zoomScale,
                                pan: pan
                            )
                            selectedPixelPoint = pixelPoint
                            let index = activeIndex
                            let requestID = UUID()
                            extractionRequestID = requestID

                            // Fallback crop while Mobile-SAM runs.
                            if let fallback = MVDTouchImageExtractor.cropAroundTouch(
                                image,
                                pixelPoint: pixelPoint
                            ) {
                                extractedImages[index] = fallback
                            }
                            isSegmenting = true

                            Task {
                                let isolated = await MVDTouchImageExtractor.extractComponentAroundTouch(
                                    image,
                                    pixelPoint: pixelPoint
                                )
                                await MainActor.run {
                                    guard extractionRequestID == requestID else { return }
                                    if let isolated {
                                        extractedImages[index] = isolated
                                    }
                                    isSegmenting = false
                                }
                            }
                        }
                    )
                    .simultaneousGesture(
                        MagnificationGesture()
                            .onChanged { value in
                                zoomScale = (baseZoom * value).clamped(to: 1...maxZoom)
                                pan = fit.clampedPan(pan, zoomScale: zoomScale)
                            }
                            .onEnded { _ in
                                baseZoom = zoomScale
                                committedPan = fit.clampedPan(committedPan, zoomScale: zoomScale)
                                pan = committedPan
                            }
                    )
                    .simultaneousGesture(
                        DragGesture(minimumDistance: 8)
                            .onChanged { value in
                                guard zoomScale > 1 else { return }
                                pan = fit.clampedPan(
                                    CGSize(
                                        width: committedPan.width + value.translation.width,
                                        height: committedPan.height + value.translation.height
                                    ),
                                    zoomScale: zoomScale
                                )
                            }
                            .onEnded { _ in
                                committedPan = pan
                            }
                    )
                }
                .frame(minHeight: 430)

                if let extracted = extractedImages[activeIndex] {
                    HStack(spacing: 10) {
                        Image(uiImage: extracted)
                            .resizable()
                            .scaledToFit()
                            .frame(width: 180, height: 140)
                            .background(Color.black)
                            .clipShape(RoundedRectangle(cornerRadius: 8))
                            Text("ISOLATED COMPONENT — \(String(format: "%.0f", extracted.size.width)) × \(String(format: "%.0f", extracted.size.height)) px")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.green)
                        Spacer()
                    }
                } else {
                    Text("Todavía no hay recorte. Tocá la parte exacta de la imagen.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                if images.count > 1 {
                    HStack {
                        Button("ANTERIOR") { move(by: -1) }
                            .disabled(isSegmenting || activeIndex == 0)
                        Spacer()
                        Text("IMAGEN \(activeIndex + 1) / \(images.count)")
                            .font(.caption.weight(.bold))
                        Spacer()
                        Button("SIGUIENTE") { move(by: 1) }
                            .disabled(isSegmenting || activeIndex == images.count - 1)
                    }
                }

                Button {
                    let results = extractedImages.keys.sorted().compactMap { index in
                        extractedImages[index].map {
                            MVDExtractedTrainingImage(sourceIndex: index, image: $0)
                        }
                    }
                    onFinish(results)
                    dismiss()
                } label: {
                    Label("USAR RECORTES SELECCIONADOS", systemImage: "checkmark.circle.fill")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .disabled(extractedImages.isEmpty)
            }
            .padding(16)
            .background(Color(uiColor: .systemGroupedBackground))
            .navigationTitle("EXTRACCIÓN DE IMAGEN")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("CANCELAR") { dismiss() }
                }
            }
        }
    }

    private func move(by delta: Int) {
        let next = (activeIndex + delta).clamped(to: 0...(images.count - 1))
        guard next != activeIndex else { return }
        activeIndex = next
        selectedPixelPoint = nil
        zoomScale = 1
        baseZoom = 1
        pan = .zero
        committedPan = .zero
    }
}

private extension Comparable {
    func clamped(to range: ClosedRange<Self>) -> Self {
        min(max(self, range.lowerBound), range.upperBound)
    }
}

// Mobile-SAM extraction path
