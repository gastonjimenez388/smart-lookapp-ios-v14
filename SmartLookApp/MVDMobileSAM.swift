import Foundation
import UIKit
import onnxruntime_objc

/// MobileSAM promptable segmenter. This is the iOS counterpart of Android's
/// SmartSegmentEngine: one positive tap is sent to the encoder/decoder pair,
/// and only the selected mask instance is rendered on a black background.
final class MVDMobileSAM {
    static let shared = MVDMobileSAM()

    private let lock = NSLock()
    private var environment: ORTEnv?
    private var encoder: ORTSession?
    private var decoder: ORTSession?

    private let inputSize = 1024
    private let threshold: Float = 0.1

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
        } catch {
            print("MobileSAM load error: \(error.localizedDescription)")
        }
    }

    func extract(_ image: UIImage, normalizedPoint: CGPoint) -> UIImage? {
        lock.lock()
        defer { lock.unlock() }
        // Keep the environment retained for the lifetime of both sessions. The
        // ORTValue tensors themselves do not need the environment as an argument.
        guard environment != nil, let encoder, let decoder else { return nil }
        // iPad photos can be 12 MP or larger. Keep the UI's original image
        // untouched, but cap the segmentation working copy so repeated taps
        // do not make the iPad terminate the app under memory pressure.
        let source = image.downsampled(maxDimension: 1024).normalizedForVision()
        guard let sourceCGImage = source.cgImage else { return nil }
        let prep = preprocess(source, inputSize: inputSize)

        do {
            let encoderInput = try makeTensor(
                values: prep.channelValues,
                shape: [1, 3, inputSize, inputSize]
            )
            let encoderOutputNames = try encoder.outputNames()
            let encoderOutputs = try encoder.run(
                withInputs: ["image": encoderInput],
                outputNames: Set(encoderOutputNames),
                runOptions: nil
            )
            guard let encoderOutputName = encoderOutputNames.sorted().first(where: { $0.lowercased().contains("embedding") }) ?? encoderOutputNames.sorted().first,
                  let embedding = encoderOutputs[encoderOutputName] else { return nil }

            // The UI reports UIKit top-left coordinates. The Core Graphics
            // raster used by this ONNX path is rotated 180° relative to that
            // display coordinate system, so compensate once at the model
            // boundary. This keeps the positive point aligned with Android's
            // Bitmap point-prompt without changing the displayed image.
            let modelNormalizedPoint = CGPoint(
                x: 1 - min(max(normalizedPoint.x, 0), 1),
                y: 1 - min(max(normalizedPoint.y, 0), 1)
            )
            let modelX = min(max(modelNormalizedPoint.x * CGFloat(sourceCGImage.width) * prep.scale + CGFloat(prep.offsetX), 0), CGFloat(inputSize - 1))
            let modelY = min(max(modelNormalizedPoint.y * CGFloat(sourceCGImage.height) * prep.scale + CGFloat(prep.offsetY), 0), CGFloat(inputSize - 1))

            let pointCoords = try makeTensor(
                values: [Float(modelX), Float(modelY)],
                shape: [1, 1, 2]
            )
            let pointLabels = try makeTensor(
                values: [1],
                shape: [1, 1]
            )
            let maskInput = try makeTensor(
                values: Array(repeating: 0, count: 256 * 256),
                shape: [1, 1, 256, 256]
            )
            let hasMaskInput = try makeTensor(
                values: [0],
                shape: [1]
            )
            let originalSize = try makeTensor(
                values: [Float(inputSize), Float(inputSize)],
                shape: [2]
            )

            let decoderOutputNames = try decoder.outputNames()
            let decoderOutputs = try decoder.run(
                withInputs: [
                    "image_embeddings": embedding,
                    "point_coords": pointCoords,
                    "point_labels": pointLabels,
                    "mask_input": maskInput,
                    "has_mask_input": hasMaskInput,
                    "orig_im_size": originalSize
                ],
                outputNames: Set(decoderOutputNames),
                runOptions: nil
            )
            guard let maskOutputName = decoderOutputNames.sorted().first(where: { name in
                guard let value = decoderOutputs[name], let shape = try? value.tensorTypeAndShapeInfo().shape.map({ $0.intValue }) else { return false }
                return shape.count >= 3 && (shape.last ?? 0) >= 32 && (shape.dropLast().last ?? 0) >= 32
            }) ?? decoderOutputNames.sorted().first,
                  let maskValue = decoderOutputs[maskOutputName] else { return nil }
            let maskData = try maskValue.tensorData()
            let maskInfo = try maskValue.tensorTypeAndShapeInfo()
            let maskShape = maskInfo.shape.map { $0.intValue }
            guard maskShape.count >= 2 else { return nil }
            let maskHeight = maskShape[maskShape.count - 2]
            let maskWidth = maskShape[maskShape.count - 1]
            guard maskWidth > 0,
                  maskHeight > 0 else { return nil }
            let maskPointer = maskData.bytes.assumingMemoryBound(to: Float.self)
            let maskValues = [Float](UnsafeBufferPointer<Float>(
                start: maskPointer,
                count: maskData.length / MemoryLayout<Float>.size
            ))
            guard maskValues.count >= maskWidth * maskHeight else { return nil }
            return render(
                maskValues: maskValues,
                maskWidth: maskWidth,
                maskHeight: maskHeight,
                source: sourceCGImage,
                prep: prep,
                normalizedPoint: modelNormalizedPoint
            )
        } catch {
            print("MobileSAM inference error: \(error.localizedDescription)")
            return nil
        }
    }

    private static func modelPath(name: String) -> String {
        Bundle.main.path(forResource: name, ofType: "onnx") ?? ""
    }

    private struct Prep {
        let channelValues: [Float]
        let scale: CGFloat
        let offsetX: Int
        let offsetY: Int
    }

    private func preprocess(_ image: UIImage, inputSize: Int) -> Prep {
        let cgImage = image.cgImage!
        let scale = min(
            CGFloat(inputSize) / CGFloat(cgImage.width),
            CGFloat(inputSize) / CGFloat(cgImage.height)
        )
        let resizedWidth = max(1, Int(CGFloat(cgImage.width) * scale))
        let resizedHeight = max(1, Int(CGFloat(cgImage.height) * scale))
        let offsetX = (inputSize - resizedWidth) / 2
        let offsetY = (inputSize - resizedHeight) / 2

        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: inputSize, height: inputSize), format: format)
        let padded = renderer.image { context in
            UIColor.black.setFill()
            context.fill(CGRect(x: 0, y: 0, width: inputSize, height: inputSize))
            image.draw(in: CGRect(x: offsetX, y: offsetY, width: resizedWidth, height: resizedHeight))
        }
        guard let paddedCGImage = padded.cgImage,
              let bitmap = rgbaBitmap(paddedCGImage, width: inputSize, height: inputSize) else {
            return Prep(channelValues: Array(repeating: 0, count: 3 * inputSize * inputSize), scale: scale, offsetX: offsetX, offsetY: offsetY)
        }
        let planeSize = inputSize * inputSize
        var values = Array(repeating: Float(0), count: planeSize * 3)
        for index in 0..<planeSize {
            let pixel = index * 4
            values[index] = Float(bitmap[pixel]) / 255
            values[planeSize + index] = Float(bitmap[pixel + 1]) / 255
            values[2 * planeSize + index] = Float(bitmap[pixel + 2]) / 255
        }
        return Prep(channelValues: values, scale: scale, offsetX: offsetX, offsetY: offsetY)
    }

    private func render(
        maskValues: [Float],
        maskWidth: Int,
        maskHeight: Int,
        source: CGImage,
        prep: Prep,
        normalizedPoint: CGPoint
    ) -> UIImage? {
        let width = source.width
        let height = source.height
        guard !maskValues.isEmpty, let sourcePixels = rgbaBitmap(source, width: width, height: height) else { return nil }
        guard maskValues.count >= maskWidth * maskHeight else { return nil }

        func maskValue(x: Int, y: Int) -> Float {
            maskValues[y * maskWidth + x]
        }
        func maskCoordinate(x: Int, y: Int) -> (Int, Int) {
            let modelX = CGFloat(x) * prep.scale + CGFloat(prep.offsetX)
            let modelY = CGFloat(y) * prep.scale + CGFloat(prep.offsetY)
            return (
                min(max(Int(modelX / CGFloat(inputSize) * CGFloat(maskWidth)), 0), maskWidth - 1),
                min(max(Int(modelY / CGFloat(inputSize) * CGFloat(maskHeight)), 0), maskHeight - 1)
            )
        }

        // MobileSAM can return a mask containing nearby objects. Keep only the
        // connected component containing (or nearest to) the user's tap.
        let tapModelX = min(max(normalizedPoint.x * CGFloat(source.width) * prep.scale + CGFloat(prep.offsetX), 0), CGFloat(inputSize - 1))
        let tapModelY = min(max(normalizedPoint.y * CGFloat(source.height) * prep.scale + CGFloat(prep.offsetY), 0), CGFloat(inputSize - 1))
        let tapX = min(max(Int(tapModelX / CGFloat(inputSize) * CGFloat(maskWidth)), 0), maskWidth - 1)
        let tapY = min(max(Int(tapModelY / CGFloat(inputSize) * CGFloat(maskHeight)), 0), maskHeight - 1)
        var seed: (Int, Int)?
        // Android sends the exact tap to MobileSAM. A wide fallback radius here
        // could jump to a nearby mask (for example a recline actuator beside a
        // roller), so keep only a tiny anti-aliasing tolerance.
        for radius in 0...3 where seed == nil {
            for dy in -radius...radius where seed == nil {
                for dx in -radius...radius {
                    let x = tapX + dx, y = tapY + dy
                    guard x >= 0, x < maskWidth, y >= 0, y < maskHeight else { continue }
                    if maskValue(x: x, y: y) > threshold { seed = (x, y); break }
                }
            }
        }
        guard let seed else { return nil }
        var selectedMask = Array(repeating: false, count: maskWidth * maskHeight)
        var queue = [seed]
        selectedMask[seed.1 * maskWidth + seed.0] = true
        var cursor = 0
        while cursor < queue.count {
            let (x, y) = queue[cursor]; cursor += 1
            for (nx, ny) in [(x - 1, y), (x + 1, y), (x, y - 1), (x, y + 1)] {
                guard nx >= 0, nx < maskWidth, ny >= 0, ny < maskHeight else { continue }
                let index = ny * maskWidth + nx
                guard !selectedMask[index], maskValue(x: nx, y: ny) > threshold else { continue }
                selectedMask[index] = true
                queue.append((nx, ny))
            }
        }

        var minX = width
        var minY = height
        var maxX = 0
        var maxY = 0
        for y in 0..<height {
            for x in 0..<width {
                let (mx, my) = maskCoordinate(x: x, y: y)
                if selectedMask[my * maskWidth + mx] {
                    minX = min(minX, x)
                    minY = min(minY, y)
                    maxX = max(maxX, x)
                    maxY = max(maxY, y)
                }
            }
        }
        guard minX < maxX, minY < maxY else { return nil }

        let outputWidth = maxX - minX + 1
        let outputHeight = maxY - minY + 1
        var output = Array(repeating: UInt8(0), count: outputWidth * outputHeight * 4)
        for y in 0..<outputHeight {
            for x in 0..<outputWidth {
                let sourceX = minX + x
                let sourceY = minY + y
                let (mx, my) = maskCoordinate(x: sourceX, y: sourceY)
                let destination = (y * outputWidth + x) * 4
                if maskValue(x: mx, y: my) > threshold {
                    let sourceIndex = (sourceY * width + sourceX) * 4
                    output[destination] = sourcePixels[sourceIndex]
                    output[destination + 1] = sourcePixels[sourceIndex + 1]
                    output[destination + 2] = sourcePixels[sourceIndex + 2]
                    output[destination + 3] = 255
                } else {
                    output[destination] = 0
                    output[destination + 1] = 0
                    output[destination + 2] = 0
                    output[destination + 3] = 255
                }
            }
        }
        guard let context = CGContext(
            data: nil,
            width: outputWidth,
            height: outputHeight,
            bitsPerComponent: 8,
            bytesPerRow: outputWidth * 4,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ), let destination = context.data?.assumingMemoryBound(to: UInt8.self) else { return nil }
        for index in output.indices {
            destination[index] = output[index]
        }
        guard let result = context.makeImage() else { return nil }
        return UIImage(cgImage: result, scale: 1, orientation: .up)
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

    private func rgbaBitmap(_ image: CGImage, width: Int, height: Int) -> [UInt8]? {
        guard let context = CGContext(
            data: nil,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: width * 4,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ), let data = context.data else { return nil }
        // Match UIKit's top-left image coordinates with the row order used by
        // the Android Bitmap path. Without this transform, off-centre taps on
        // portrait photos can be mirrored vertically before MobileSAM sees them.
        context.translateBy(x: 0, y: CGFloat(height))
        context.scaleBy(x: 1, y: -1)
        context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        let pointer = data.assumingMemoryBound(to: UInt8.self)
        return Array(UnsafeBufferPointer(start: pointer, count: width * height * 4))
    }
}



// MARK: - Image preparation helpers
// These helpers are kept beside MobileSAM so the iOS inference path can use
// the same orientation and maximum working bitmap size as Android v12.3.
private extension UIImage {
    func downsampled(maxDimension: CGFloat) -> UIImage {
        let pixelWidth = max(size.width * scale, 1)
        let pixelHeight = max(size.height * scale, 1)
        let longestSide = max(pixelWidth, pixelHeight)
        guard longestSide > maxDimension else { return self }

        let factor = maxDimension / longestSide
        let targetSize = CGSize(
            width: max(1, floor(pixelWidth * factor)),
            height: max(1, floor(pixelHeight * factor))
        )
        var format = UIGraphicsImageRendererFormat.default()
        format.scale = 1
        format.opaque = true
        return UIGraphicsImageRenderer(size: targetSize, format: format).image { _ in
            draw(in: CGRect(origin: .zero, size: targetSize))
        }
    }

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
}
