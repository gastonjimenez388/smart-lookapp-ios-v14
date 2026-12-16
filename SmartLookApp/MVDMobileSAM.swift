import Foundation
import UIKit
import CoreGraphics
import onnxruntime_objc

private enum MVDTopLeftRaster {
    static let bitmapInfo = CGBitmapInfo.byteOrder32Big.rawValue
        | CGImageAlphaInfo.premultipliedLast.rawValue

    static func pixels(_ image: CGImage) -> [UInt8]? {
        guard let context = CGContext(
            data: nil,
            width: image.width,
            height: image.height,
            bitsPerComponent: 8,
            bytesPerRow: image.width * 4,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: bitmapInfo
        ), let data = context.data else { return nil }
        context.setBlendMode(.copy)
        context.interpolationQuality = .none
        context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        let pointer = data.assumingMemoryBound(to: UInt8.self)
        return Array(UnsafeBufferPointer(start: pointer, count: image.width * image.height * 4))
    }

    static func image(_ pixels: [UInt8], width: Int, height: Int) -> CGImage? {
        guard width > 0, height > 0, pixels.count == width * height * 4,
              let provider = CGDataProvider(data: Data(pixels) as CFData) else { return nil }
        return CGImage(width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32,
                       bytesPerRow: width * 4, space: CGColorSpaceCreateDeviceRGB(),
                       bitmapInfo: CGBitmapInfo(rawValue: bitmapInfo), provider: provider,
                       decode: nil, shouldInterpolate: false, intent: .defaultIntent)
    }
}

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
        extract(image, positivePoints: [normalizedPoint], negativePoints: [])
    }

    /// Interactive promptable extraction. Android keeps the encoder result
    /// and refines the decoder with positive and negative points. iPad uses
    /// the same prompt contract, allowing a trainer to include the NLG/roller
    /// and exclude the surrounding aircraft or seat.
    func extract(_ image: UIImage, positivePoints: [CGPoint], negativePoints: [CGPoint]) -> UIImage? {
        lock.lock()
        defer { lock.unlock() }
        // Keep the environment retained for the lifetime of both sessions. The
        // ORTValue tensors themselves do not need the environment as an argument.
        guard environment != nil, let encoder, let decoder else { return nil }
        // Match the calibrated Android pipeline: orientation is normalized once
        // at the boundary, then the original pixel geometry is letterboxed to
        // the model input. Do not add a second working-image resize here: it
        // changes the tap-to-source mapping and the final crop coordinates.
        let source = image.normalizedForVision()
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
            // Android consumes result.get(0). Preserve that model-output
            // contract instead of choosing an output by an arbitrary name.
            guard let encoderOutputName = encoderOutputNames.first,
                  let embedding = encoderOutputs[encoderOutputName] else { return nil }

            let promptPoints: [CGPoint] = positivePoints + negativePoints
            guard !positivePoints.isEmpty else { return nil }
            var modelPoints: [Float] = []
            modelPoints.reserveCapacity(promptPoints.count * 2)
            for prompt in promptPoints {
                let px = prompt.x * CGFloat(sourceCGImage.width) * prep.scale + CGFloat(prep.offsetX)
                let py = prompt.y * CGFloat(sourceCGImage.height) * prep.scale + CGFloat(prep.offsetY)
                modelPoints.append(Float(min(max(px, 0), CGFloat(inputSize - 1))))
                modelPoints.append(Float(min(max(py, 0), CGFloat(inputSize - 1))))
            }
            let pointCoords = try makeTensor(values: modelPoints, shape: [1, promptPoints.count, 2])
            let pointLabels = try makeTensor(
                values: Array(repeating: Float(1), count: positivePoints.count) +
                    Array(repeating: Float(0), count: negativePoints.count),
                shape: [1, promptPoints.count]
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
            // Android consumes result.get(0) as the mask and result.get(1) as
            // IoU. Keep the same first-output selection for this one-tap path.
            guard let maskOutputName = decoderOutputNames.first,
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
            let allMaskValues = [Float](UnsafeBufferPointer<Float>(
                start: maskPointer,
                count: maskData.length / MemoryLayout<Float>.size
            ))
            let planeSize = maskWidth * maskHeight
            guard allMaskValues.count >= planeSize else { return nil }
            // Android consumes result.get(0) directly. The validated iOS
            // V12.7 extractor used the first mask plane as well. Do not pick
            // another proposal by tap score because that can select the
            // surrounding aircraft instead of the requested NLG assembly.
            let maskValues = Array(allMaskValues[0..<planeSize])
            return render(
                maskValues: maskValues,
                maskWidth: maskWidth,
                maskHeight: maskHeight,
                source: sourceCGImage,
                prep: prep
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
        format.opaque = true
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
        prep: Prep
    ) -> UIImage? {
        let width = source.width
        let height = source.height
        guard !maskValues.isEmpty, let sourcePixels = rgbaBitmap(source, width: width, height: height) else { return nil }
        guard maskValues.count >= maskWidth * maskHeight else { return nil }

        // Keep the complete foreground mask. This is the behavior validated
        // in V12.7 and is important for assemblies such as NLG, where the
        // strut, wheel and nearby connected pieces form one reference.
        let selected = maskValues.map { $0 > threshold }
        var minX = maskWidth
        var minY = maskHeight
        var maxX = 0
        var maxY = 0
        for y in 0..<maskHeight {
            for x in 0..<maskWidth where selected[y * maskWidth + x] {
                minX = min(minX, x)
                minY = min(minY, y)
                maxX = max(maxX, x)
                maxY = max(maxY, y)
            }
        }
        guard minX < maxX, minY < maxY else { return nil }

        func maskToSource(_ mx: Int, _ my: Int) -> (Int, Int) {
            let sourceX = Int((CGFloat(mx) - CGFloat(prep.offsetX)) / prep.scale)
            let sourceY = Int((CGFloat(my) - CGFloat(prep.offsetY)) / prep.scale)
            return (
                min(max(sourceX, 0), max(0, width - 1)),
                min(max(sourceY, 0), max(0, height - 1))
            )
        }

        let (left, top) = maskToSource(minX, minY)
        let (right, bottom) = maskToSource(maxX, maxY)
        let outputWidth = min(width - left, max(1, right - left + 1))
        let outputHeight = min(height - top, max(1, bottom - top + 1))
        var output = Array(repeating: UInt8(0), count: outputWidth * outputHeight * 4)
        for y in 0..<outputHeight {
            for x in 0..<outputWidth {
                let sourceX = left + x
                let sourceY = top + y
                let mx = min(max(Int(CGFloat(sourceX) * prep.scale) + prep.offsetX, 0), maskWidth - 1)
                let my = min(max(Int(CGFloat(sourceY) * prep.scale) + prep.offsetY, 0), maskHeight - 1)
                let destination = (y * outputWidth + x) * 4
                if selected[my * maskWidth + mx] {
                    let sourceIndex = (sourceY * width + sourceX) * 4
                    output[destination] = sourcePixels[sourceIndex]
                    output[destination + 1] = sourcePixels[sourceIndex + 1]
                    output[destination + 2] = sourcePixels[sourceIndex + 2]
                    output[destination + 3] = 255
                } else {
                    output[destination] = 0
                    output[destination + 1] = 0
                    output[destination + 2] = 0
                    output[destination + 3] = 0
                }
            }
        }
        // `output` is laid out row 0 first, matching the top-left pixel order
        // used by `rgbaBitmap`. Build the CGImage directly from that buffer so
        // Core Graphics cannot introduce a second vertical transform. The
        // source was already rendered to `.up`, so the crop must also be `.up`;
        // applying the original EXIF orientation again would rotate it twice.
        guard let result = MVDTopLeftRaster.image(output, width: outputWidth, height: outputHeight) else { return nil }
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
        guard image.width == width, image.height == height else { return nil }
        return MVDTopLeftRaster.pixels(image)
    }
}
