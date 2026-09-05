import Foundation
import UIKit
import CoreGraphics
import onnxruntime_objc

// MARK: - Android extraction data types ported to Swift

/// Equivalent of Android's TouchPoint.kt. Coordinates are pixels in the
/// normalized, top-left-origin working bitmap.
struct MVDTouchPoint {
    let x: Float
    let y: Float
}

/// Equivalent of Android's SegmentResult.kt.
struct MVDSegmentResult {
    let maskImage: UIImage
    let extractedImage: UIImage
    let boundingLeft: Int
    let boundingTop: Int
    let boundingRight: Int
    let boundingBottom: Int

    var width: Int { boundingRight - boundingLeft }
    var height: Int { boundingBottom - boundingTop }
    var centerX: Int { boundingLeft + width / 2 }
    var centerY: Int { boundingTop + height / 2 }
}

/// iOS equivalent of BitmapUtils.kt. PhotosPicker and UIImage already provide
/// the URI-to-bitmap step on iOS; these helpers keep the raster orientation and
/// working-size rules explicit for the segmentation pipeline.
enum MVDBitmapUtils {
    static func image(from data: Data) -> UIImage? {
        UIImage(data: data)
    }

    static func normalized(_ image: UIImage) -> UIImage {
        guard image.imageOrientation != .up || image.scale != 1 else { return image }
        let targetSize = CGSize(
            width: max(image.size.width * image.scale, 1),
            height: max(image.size.height * image.scale, 1)
        )
        var format = UIGraphicsImageRendererFormat.default()
        format.scale = 1
        format.opaque = true
        return UIGraphicsImageRenderer(size: targetSize, format: format).image { _ in
            image.draw(in: CGRect(origin: .zero, size: targetSize))
        }
    }

    static func downsampled(_ image: UIImage, maxDimension: CGFloat) -> UIImage {
        guard let cgImage = image.cgImage else { return image }
        let pixelWidth = CGFloat(cgImage.width)
        let pixelHeight = CGFloat(cgImage.height)
        let longestSide = max(pixelWidth, pixelHeight)
        guard longestSide > maxDimension else { return image }

        let factor = maxDimension / longestSide
        let targetSize = CGSize(
            width: max(1, floor(pixelWidth * factor)),
            height: max(1, floor(pixelHeight * factor))
        )
        var format = UIGraphicsImageRendererFormat.default()
        format.scale = 1
        format.opaque = true
        return UIGraphicsImageRenderer(size: targetSize, format: format).image { _ in
            image.draw(in: CGRect(origin: .zero, size: targetSize))
        }
    }

    /// Returns RGBA bytes in the same top-left, row-major order as Android's
    /// Bitmap.getPixels(). This is the single raster boundary used by both the
    /// encoder tensor and the extracted output.
    static func rgbaPixels(_ image: CGImage) -> [UInt8]? {
        let width = image.width
        let height = image.height
        guard width > 0, height > 0,
              let context = CGContext(
                  data: nil,
                  width: width,
                  height: height,
                  bitsPerComponent: 8,
                  bytesPerRow: width * 4,
                  space: CGColorSpaceCreateDeviceRGB(),
                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
              ),
              let data = context.data else { return nil }

        // CGContext storage is bottom-up. Flip the destination coordinate
        // system once so byte row zero is the visual top row, matching Android.
        context.translateBy(x: 0, y: CGFloat(height))
        context.scaleBy(x: 1, y: -1)
        context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))

        let pointer = data.assumingMemoryBound(to: UInt8.self)
        return Array(UnsafeBufferPointer(start: pointer, count: width * height * 4))
    }

    static func imageFromRGBA(_ bytes: [UInt8], width: Int, height: Int) -> UIImage? {
        guard width > 0, height > 0, bytes.count >= width * height * 4,
              let provider = CGDataProvider(data: Data(bytes) as CFData),
              let cgImage = CGImage(
                  width: width,
                  height: height,
                  bitsPerComponent: 8,
                  bitsPerPixel: 32,
                  bytesPerRow: width * 4,
                  space: CGColorSpaceCreateDeviceRGB(),
                  bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
                  provider: provider,
                  decode: nil,
                  shouldInterpolate: false,
                  intent: .defaultIntent
              ) else { return nil }
        // Force upright orientation via UIGraphics (avoids inverted display).
        var format = UIGraphicsImageRendererFormat.default()
        format.scale = 1
        format.opaque = false
        let size = CGSize(width: width, height: height)
        return UIGraphicsImageRenderer(size: size, format: format).image { _ in
            UIImage(cgImage: cgImage, scale: 1, orientation: .up)
                .draw(in: CGRect(origin: .zero, size: size))
        }
    }
}

/// Equivalent of BitmapTensorConverter.kt: RGB planar floats, normalized to
/// 0...1, with the same [1, 3, H, W] layout used by MobileSAM on Android.
enum MVDBitmapTensorConverter {
    static func bitmapToFloatArray(_ image: UIImage) -> [Float]? {
        guard let cgImage = image.cgImage,
              let pixels = MVDBitmapUtils.rgbaPixels(cgImage) else { return nil }

        let planeSize = cgImage.width * cgImage.height
        var values = Array(repeating: Float(0), count: 3 * planeSize)
        for index in 0..<planeSize {
            let pixel = index * 4
            values[index] = Float(pixels[pixel]) / 255
            values[planeSize + index] = Float(pixels[pixel + 1]) / 255
            values[2 * planeSize + index] = Float(pixels[pixel + 2]) / 255
        }
        return values
    }
}

// MARK: - Android SmartSegmentEngine port

/// MobileSAM promptable segmenter. The data flow mirrors Android's
/// SmartSegmentEngine.kt: reset -> preprocess -> point prompt -> encoder ->
/// decoder -> thresholded mask -> source-space bounding box -> masked crop.
final class MVDMobileSAM {
    static let shared = MVDMobileSAM()

    private let lock = NSLock()
    private var environment: ORTEnv?
    private var encoder: ORTSession?
    private var decoder: ORTSession?

    private let inputSize = 1024
    private let threshold: Float = 0.1

    private var imageEmbeddings: ORTValue?
    private var previousMask: ORTValue?
    private var positivePoints: [MVDTouchPoint] = []
    private var negativePoints: [MVDTouchPoint] = []
    private var currentPrep: Prep?
    private var sourceImage: CGImage?

    private init() {
        do {
            let env = try ORTEnv(loggingLevel: .warning)
            let options = try ORTSessionOptions()
            environment = env
            encoder = try ORTSession(
                env: env,
                modelPath: Self.modelPath(name: "mobile_sam_encoder"),
                sessionOptions: options
            )
            decoder = try ORTSession(
                env: env,
                modelPath: Self.modelPath(name: "mobile_sam"),
                sessionOptions: options
            )
            print("MobileSAM encoder and decoder loaded")
        } catch {
            print("MobileSAM load error: \(error.localizedDescription)")
        }
    }

    /// Normalized 0...1 → pixel on working bitmap (Android-compatible).
    func extract(_ image: UIImage, normalizedPoint: CGPoint) -> UIImage? {
        let working = image.normalizedForVision().downsampled(maxDimension: CGFloat(inputSize))
        guard let cgImage = working.cgImage else { return nil }
        let x = min(max(normalizedPoint.x, 0), 1) * CGFloat(max(cgImage.width - 1, 1))
        let y = min(max(normalizedPoint.y, 0), 1) * CGFloat(max(cgImage.height - 1, 1))
        return startSegmentation(
            source: working,
            touchPoint: MVDTouchPoint(x: Float(x), y: Float(y))
        )?.extractedImage
    }

    /// Pixel-space entry matching Android touchX/touchY on the source Bitmap.
    /// pixelPoint must be in the same pixel space as the image shown in the UI.
    func extract(_ image: UIImage, pixelPoint: CGPoint) -> UIImage? {
        let working = image.normalizedForVision().downsampled(maxDimension: CGFloat(inputSize))
        guard let cg = working.cgImage else { return nil }
        let uiW = max(CGFloat(image.cgImage?.width ?? Int(image.size.width * image.scale)), 1)
        let uiH = max(CGFloat(image.cgImage?.height ?? Int(image.size.height * image.scale)), 1)
        let scaleX = CGFloat(cg.width) / uiW
        let scaleY = CGFloat(cg.height) / uiH
        let x = min(max(pixelPoint.x * scaleX, 0), CGFloat(cg.width - 1))
        let y = min(max(pixelPoint.y * scaleY, 0), CGFloat(cg.height - 1))
        return startSegmentation(
            source: working,
            touchPoint: MVDTouchPoint(x: Float(x), y: Float(y))
        )?.extractedImage
    }

    /// Android startSegmentation(source, touchX, touchY).
    /// touchPoint is in working-bitmap pixel space (top-left origin).
    func startSegmentation(source: UIImage, touchPoint: MVDTouchPoint) -> MVDSegmentResult? {
        lock.lock()
        defer { lock.unlock() }
        resetLocked()

        guard environment != nil, encoder != nil, decoder != nil else { return nil }
        let working = source.normalizedForVision().downsampled(maxDimension: CGFloat(inputSize))
        guard let sourceCGImage = working.cgImage else { return nil }

        sourceImage = sourceCGImage
        currentPrep = preprocess(sourceCGImage)
        guard let prep = currentPrep else { return nil }

        // Same formula as Android: modelX = touchX * scale + offsetX
        let modelX = min(max(CGFloat(touchPoint.x) * prep.scale + CGFloat(prep.offsetX), 0), CGFloat(inputSize - 1))
        let modelY = min(max(CGFloat(touchPoint.y) * prep.scale + CGFloat(prep.offsetY), 0), CGFloat(inputSize - 1))
        positivePoints.append(MVDTouchPoint(x: Float(modelX), y: Float(modelY)))

        guard let embeddings = runEncoder(prep: prep) else { return nil }
        imageEmbeddings = embeddings
        return runDecoder(usePreviousMask: false)
    }

    /// Direct pixel-space equivalent of Android's addPoint(). It is retained
    /// for future multi-point training even though the current iOS sheet uses
    /// one positive point per extracted image.
    func addPoint(touchPoint: MVDTouchPoint, isPositive: Bool = true) -> MVDSegmentResult? {
        lock.lock()
        defer { lock.unlock() }
        guard let prep = currentPrep, imageEmbeddings != nil else { return nil }

        let modelX = min(max(CGFloat(touchPoint.x) * prep.scale + CGFloat(prep.offsetX), 0), CGFloat(inputSize - 1))
        let modelY = min(max(CGFloat(touchPoint.y) * prep.scale + CGFloat(prep.offsetY), 0), CGFloat(inputSize - 1))
        let point = MVDTouchPoint(x: Float(modelX), y: Float(modelY))
        if isPositive { positivePoints.append(point) } else { negativePoints.append(point) }
        return runDecoder(usePreviousMask: true)
    }

    func reset() {
        lock.lock()
        defer { lock.unlock() }
        resetLocked()
    }

    private func resetLocked() {
        imageEmbeddings = nil
        previousMask = nil
        positivePoints.removeAll(keepingCapacity: true)
        negativePoints.removeAll(keepingCapacity: true)
        currentPrep = nil
        sourceImage = nil
    }

    private static func modelPath(name: String) -> String {
        Bundle.main.path(forResource: name, ofType: "onnx") ?? ""
    }

    private struct Prep {
        let bitmap: CGImage
        let channelValues: [Float]
        let scale: CGFloat
        let offsetX: Int
        let offsetY: Int
    }

    /// Same aspect-fit resize and centered black padding as Android.
    private func preprocess(_ bitmap: CGImage) -> Prep? {
        let scale = min(
            CGFloat(inputSize) / CGFloat(bitmap.width),
            CGFloat(inputSize) / CGFloat(bitmap.height)
        )
        let newWidth = max(1, Int(CGFloat(bitmap.width) * scale))
        let newHeight = max(1, Int(CGFloat(bitmap.height) * scale))
        let offsetX = (inputSize - newWidth) / 2
        let offsetY = (inputSize - newHeight) / 2

        var format = UIGraphicsImageRendererFormat.default()
        format.scale = 1
        format.opaque = true
        let renderer = UIGraphicsImageRenderer(
            size: CGSize(width: inputSize, height: inputSize),
            format: format
        )
        let padded = renderer.image { context in
            UIColor.black.setFill()
            context.fill(CGRect(x: 0, y: 0, width: inputSize, height: inputSize))
            UIImage(cgImage: bitmap, scale: 1, orientation: .up).draw(
                in: CGRect(x: offsetX, y: offsetY, width: newWidth, height: newHeight)
            )
        }
        guard let paddedCGImage = padded.cgImage,
              let channelValues = MVDBitmapTensorConverter.bitmapToFloatArray(padded) else {
            return nil
        }
        return Prep(
            bitmap: paddedCGImage,
            channelValues: channelValues,
            scale: scale,
            offsetX: offsetX,
            offsetY: offsetY
        )
    }

    private func runEncoder(prep: Prep) -> ORTValue? {
        guard let encoder else { return nil }
        do {
            let input = try makeTensor(
                values: prep.channelValues,
                shape: [1, 3, inputSize, inputSize]
            )
            let names = try encoder.outputNames()
            let outputs = try encoder.run(
                withInputs: ["image": input],
                outputNames: Set(names),
                runOptions: nil
            )
            let name = names.sorted().first(where: { $0.lowercased().contains("embedding") }) ?? names.sorted().first
            guard let name else { return nil }
            return outputs[name]
        } catch {
            print("MobileSAM encoder error: \(error.localizedDescription)")
            return nil
        }
    }

    private func runDecoder(usePreviousMask: Bool) -> MVDSegmentResult? {
        guard let decoder, let embeddings = imageEmbeddings,
              let prep = currentPrep else { return nil }

        let allPoints = positivePoints + negativePoints
        let coordinates = allPoints.flatMap { [ $0.x, $0.y ] }
        let labels = Array(repeating: Float(1), count: positivePoints.count)
            + Array(repeating: Float(-1), count: negativePoints.count)

        do {
            let pointCoords = try makeTensor(
                values: coordinates,
                shape: [1, allPoints.count, 2]
            )
            let pointLabels = try makeTensor(
                values: labels,
                shape: [1, allPoints.count]
            )
            let maskInput: ORTValue
            if usePreviousMask, let previousMask {
                maskInput = previousMask
            } else {
                maskInput = try makeTensor(
                    values: Array(repeating: Float(0), count: 256 * 256),
                    shape: [1, 1, 256, 256]
                )
            }
            let hasMaskInput = try makeTensor(
                values: [usePreviousMask ? Float(1) : Float(0)],
                shape: [1]
            )
            // MobileSAM's decoder resizes its "masks" output to exactly this
            // size (see the Resize node feeding the "masks" output in the
            // graph) — this must stay inputSize x inputSize because every
            // downstream coordinate (prep.scale/offsetX/offsetY) is expressed
            // in that same 1024x1024 padded space.
            let originalSize = try makeTensor(
                values: [Float(inputSize), Float(inputSize)],
                shape: [2]
            )

            let names = try decoder.outputNames()
            let outputs = try decoder.run(
                withInputs: [
                    "image_embeddings": embeddings,
                    "point_coords": pointCoords,
                    "point_labels": pointLabels,
                    "mask_input": maskInput,
                    "has_mask_input": hasMaskInput,
                    "orig_im_size": originalSize
                ],
                outputNames: Set(names),
                runOptions: nil
            )

            // IMPORTANT: MobileSAM's decoder graph exposes three outputs —
            // "masks" (already resized to orig_im_size, i.e. 1024x1024 here),
            // "iou_predictions" ([N,4], confidence per candidate mask), and
            // "low_res_masks" (the raw, UN-resized 256x256 mask).
            //
            // The previous heuristic picked whichever output name sorted
            // first alphabetically among outputs whose last two dimensions
            // were >= 32. Alphabetically "low_res_masks" sorts before
            // "masks", so it silently picked the 256x256 RAW mask instead of
            // the 1024x1024 resized one — while every coordinate below
            // (prep.scale/offsetX/offsetY) assumes 1024x1024 space. That 4x
            // scale mismatch is exactly what made the extracted crop land on
            // a different part of the image than the tap. Android never hits
            // this because Kotlin's `result.get(0)` grabs the decoder's
            // first declared output, which is "masks" by construction.
            //
            // Fix: ask for "masks" by name explicitly. Only fall back to the
            // old shape-based guess if a differently-exported model doesn't
            // have that exact output name.
            let maskName: String
            if names.contains("masks") {
                maskName = "masks"
            } else if let guessed = names.sorted().first(where: { name in
                guard let value = outputs[name],
                      let shape = try? value.tensorTypeAndShapeInfo().shape.map({ $0.intValue }) else { return false }
                return shape.count >= 2 && (shape.last ?? 0) >= 32 && (shape[shape.count - 2] >= 32)
            }) {
                maskName = guessed
            } else {
                return nil
            }
            guard let maskValue = outputs[maskName] else { return nil }

            let shape = try maskValue.tensorTypeAndShapeInfo().shape.map { $0.intValue }
            guard shape.count >= 2 else { return nil }
            let maskHeight = shape[shape.count - 2]
            let maskWidth = shape[shape.count - 1]
            guard maskWidth > 0, maskHeight > 0 else { return nil }

            // With a single point prompt, MobileSAM's decoder returns
            // several candidate masks at once — this model returns 4, at
            // different granularities (whole object / part / sub-part /
            // etc.) — stacked as [1, numCandidates, H, W], plus one
            // confidence score per candidate in "iou_predictions"
            // ([1, numCandidates]). Blindly reading candidate 0 (what both
            // this file and the Kotlin SmartSegmentEngine used to do) picks
            // whichever granularity happens to be first, which is sometimes
            // a completely different region of the image than the tap —
            // that's the "extracted the wrong/mirrored-looking chunk"
            // symptom. The correct approach (standard SAM usage) is to pick
            // the candidate with the highest IoU score.
            let numCandidates = shape.count >= 4 ? shape[shape.count - 3] : 1
            let maskPlaneSize = maskWidth * maskHeight

            var bestCandidate = 0
            if numCandidates > 1, let iouValue = outputs["iou_predictions"] {
                let iouData = try iouValue.tensorData()
                let iouShape = try iouValue.tensorTypeAndShapeInfo().shape.map { $0.intValue }
                let iouCount = iouShape.reduce(1, *)
                if iouCount >= numCandidates {
                    let iouPointer = iouData.bytes.assumingMemoryBound(to: Float.self)
                    let iouValues = Array(UnsafeBufferPointer<Float>(start: iouPointer, count: numCandidates))
                    if let maxIndex = iouValues.indices.max(by: { iouValues[$0] < iouValues[$1] }) {
                        bestCandidate = maxIndex
                    }
                }
            }

            let data = try maskValue.tensorData()
            let pointer = data.bytes.assumingMemoryBound(to: Float.self)
            let totalFloats = data.length / MemoryLayout<Float>.size
            let candidateOffset = bestCandidate * maskPlaneSize
            guard candidateOffset + maskPlaneSize <= totalFloats else { return nil }
            let values = Array(UnsafeBufferPointer<Float>(
                start: pointer + candidateOffset,
                count: maskPlaneSize
            ))

            // Keep the matching low-res candidate as the next `mask_input`
            // hint (it must stay [1,1,256,256] — reusing the full
            // multi-candidate tensor here would feed the decoder the wrong
            // shape on the next refinement tap).
            if let lowRes = outputs["low_res_masks"],
               let lowResData = try? lowRes.tensorData(),
               let lowResShape = try? lowRes.tensorTypeAndShapeInfo().shape.map({ $0.intValue }),
               lowResShape.count >= 2 {
                let lowResH = lowResShape[lowResShape.count - 2]
                let lowResW = lowResShape[lowResShape.count - 1]
                let lowResPlane = lowResW * lowResH
                let lowResPointer = lowResData.bytes.assumingMemoryBound(to: Float.self)
                let lowResOffset = bestCandidate * lowResPlane
                let lowResTotal = lowResData.length / MemoryLayout<Float>.size
                if lowResOffset + lowResPlane <= lowResTotal {
                    let lowResValues = Array(UnsafeBufferPointer<Float>(
                        start: lowResPointer + lowResOffset,
                        count: lowResPlane
                    ))
                    previousMask = try? makeTensor(values: lowResValues, shape: [1, 1, lowResH, lowResW])
                }
            } else {
                previousMask = maskValue
            }

            return buildSegmentResult(
                maskValues: values,
                maskWidth: maskWidth,
                maskHeight: maskHeight,
                prep: prep
            )
        } catch {
            print("MobileSAM decoder error: \(error.localizedDescription)")
            return nil
        }
    }

    /// Optimized: single bbox scan + one crop pass. Silhouette on opaque black.
    private func buildSegmentResult(
        maskValues: [Float],
        maskWidth: Int,
        maskHeight: Int,
        prep: Prep
    ) -> MVDSegmentResult? {
        guard let source = sourceImage,
              let sourcePixels = MVDBitmapUtils.rgbaPixels(source) else { return nil }
        let sourceWidth = source.width
        let sourceHeight = source.height
        let invScale = 1.0 / max(prep.scale, 0.0001)
        let offX = prep.offsetX
        let offY = prep.offsetY
        let thr = threshold

        // 1) BBox on mask (tight loop, no function calls).
        var minX = maskWidth, minY = maskHeight, maxX = 0, maxY = 0
        maskValues.withUnsafeBufferPointer { buf in
            for y in 0..<maskHeight {
                let row = y * maskWidth
                for x in 0..<maskWidth where buf[row + x] > thr {
                    if x < minX { minX = x }
                    if x > maxX { maxX = x }
                    if y < minY { minY = y }
                    if y > maxY { maxY = y }
                }
            }
        }
        guard minX < maxX, minY < maxY else { return nil }

        let originalLeft = max(0, min(sourceWidth - 1, Int(CGFloat(minX - offX) * invScale)))
        let originalTop = max(0, min(sourceHeight - 1, Int(CGFloat(minY - offY) * invScale)))
        let originalRight = max(0, min(sourceWidth - 1, Int(CGFloat(maxX - offX) * invScale)))
        let originalBottom = max(0, min(sourceHeight - 1, Int(CGFloat(maxY - offY) * invScale)))
        let cropWidth = max(1, originalRight - originalLeft + 1)
        let cropHeight = max(1, originalBottom - originalTop + 1)

        // 2) Silhouette: black opaque + copy RGB only where mask is on.
        var extractedBytes = [UInt8](repeating: 0, count: cropWidth * cropHeight * 4)
        let scale = prep.scale
        extractedBytes.withUnsafeMutableBufferPointer { out in
            // Pre-set alpha=255 (opaque black).
            for i in stride(from: 3, to: out.count, by: 4) {
                out[i] = 255
            }
            sourcePixels.withUnsafeBufferPointer { src in
                maskValues.withUnsafeBufferPointer { mask in
                    for y in 0..<cropHeight {
                        let sourceY = originalTop + y
                        let modelY = min(max(Int(CGFloat(sourceY) * scale + CGFloat(offY)), 0), maskHeight - 1)
                        let maskRow = modelY * maskWidth
                        let outRow = y * cropWidth * 4
                        let srcRow = sourceY * sourceWidth * 4
                        for x in 0..<cropWidth {
                            let sourceX = originalLeft + x
                            let modelX = min(max(Int(CGFloat(sourceX) * scale + CGFloat(offX)), 0), maskWidth - 1)
                            if mask[maskRow + modelX] > thr {
                                let s = srcRow + sourceX * 4
                                let d = outRow + x * 4
                                out[d] = src[s]
                                out[d + 1] = src[s + 1]
                                out[d + 2] = src[s + 2]
                            }
                        }
                    }
                }
            }
        }

        guard let extractedImage = MVDBitmapUtils.imageFromRGBA(
            extractedBytes,
            width: cropWidth,
            height: cropHeight
        ) else { return nil }

        // 3) Lightweight mask preview (only over bbox, not full image).
        var maskBytes = [UInt8](repeating: 0, count: sourceWidth * sourceHeight * 4)
        maskBytes.withUnsafeMutableBufferPointer { out in
            maskValues.withUnsafeBufferPointer { mask in
                for my in minY...maxY {
                    let maskRow = my * maskWidth
                    let oy = max(0, min(sourceHeight - 1, Int(CGFloat(my - offY) * invScale)))
                    let outRow = oy * sourceWidth * 4
                    for mx in minX...maxX where mask[maskRow + mx] > thr {
                        let ox = max(0, min(sourceWidth - 1, Int(CGFloat(mx - offX) * invScale)))
                        let i = outRow + ox * 4
                        out[i] = 0
                        out[i + 1] = 180
                        out[i + 2] = 255
                        out[i + 3] = 160
                    }
                }
            }
        }
        let maskImage = MVDBitmapUtils.imageFromRGBA(
            maskBytes,
            width: sourceWidth,
            height: sourceHeight
        ) ?? extractedImage

        return MVDSegmentResult(
            maskImage: maskImage,
            extractedImage: extractedImage,
            boundingLeft: originalLeft,
            boundingTop: originalTop,
            boundingRight: originalRight + 1,
            boundingBottom: originalBottom + 1
        )
    }

    private func makeTensor(values: [Float], shape: [Int]) throws -> ORTValue {
        let data = values.withUnsafeBytes { raw in
            NSMutableData(bytes: raw.baseAddress!, length: values.count * MemoryLayout<Float>.size)
        }
        return try ORTValue(
            tensorData: data,
            elementType: .float,
            shape: shape.map { NSNumber(value: $0) }
        )
    }
}

private extension UIImage {
    /// UIKit orientation normalization equivalent to Android's physical
    /// Bitmap orientation before it enters SmartSegmentEngine.
    func normalizedForVision() -> UIImage {
        guard imageOrientation != .up || scale != 1 else { return self }
        let targetSize = CGSize(
            width: max(size.width * scale, 1),
            height: max(size.height * scale, 1)
        )
        var format = UIGraphicsImageRendererFormat.default()
        format.scale = 1
        format.opaque = true
        return UIGraphicsImageRenderer(size: targetSize, format: format).image { _ in
            draw(in: CGRect(origin: .zero, size: targetSize))
        }
    }

    func downsampled(maxDimension: CGFloat) -> UIImage {
        let normalized = normalizedForVision()
        guard let cgImage = normalized.cgImage else { return normalized }
        let pixelWidth = CGFloat(cgImage.width)
        let pixelHeight = CGFloat(cgImage.height)
        let longestSide = max(pixelWidth, pixelHeight)
        guard longestSide > maxDimension else { return normalized }

        let factor = maxDimension / longestSide
        let targetSize = CGSize(
            width: max(1, floor(pixelWidth * factor)),
            height: max(1, floor(pixelHeight * factor))
        )
        var format = UIGraphicsImageRendererFormat.default()
        format.scale = 1
        format.opaque = true
        return UIGraphicsImageRenderer(size: targetSize, format: format).image { _ in
            normalized.draw(in: CGRect(origin: .zero, size: targetSize))
        }
    }
}

private extension Comparable {
    func clamped(to range: ClosedRange<Self>) -> Self {
        min(max(self, range.lowerBound), range.upperBound)
    }
}
