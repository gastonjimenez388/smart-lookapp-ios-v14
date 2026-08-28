import Foundation
import UIKit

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
            let options = ORTSessionOptions()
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
        guard let environment, let encoder, let decoder else { return nil }
        let source = image.normalizedForVision()
        guard let sourceCGImage = source.cgImage else { return nil }
        let prep = preprocess(source, inputSize: inputSize)

        do {
            let encoderInput = try makeTensor(
                environment: environment,
                values: prep.channelValues,
                shape: [1, 3, inputSize, inputSize]
            )
            let encoderOutputs = try encoder.run(
                withInputs: ["image": encoderInput],
                outputNames: nil,
                runOptions: nil
            )
            guard let embedding = encoderOutputs.values.first else { return nil }

            let modelX = min(max(normalizedPoint.x * CGFloat(sourceCGImage.width) * prep.scale + CGFloat(prep.offsetX), 0), CGFloat(inputSize - 1))
            let modelY = min(max(normalizedPoint.y * CGFloat(sourceCGImage.height) * prep.scale + CGFloat(prep.offsetY), 0), CGFloat(inputSize - 1))

            let pointCoords = try makeTensor(
                environment: environment,
                values: [Float(modelX), Float(modelY)],
                shape: [1, 1, 2]
            )
            let pointLabels = try makeTensor(
                environment: environment,
                values: [1],
                shape: [1, 1]
            )
            let maskInput = try makeTensor(
                environment: environment,
                values: Array(repeating: 0, count: 256 * 256),
                shape: [1, 1, 256, 256]
            )
            let hasMaskInput = try makeTensor(
                environment: environment,
                values: [0],
                shape: [1]
            )
            let originalSize = try makeTensor(
                environment: environment,
                values: [Float(inputSize), Float(inputSize)],
                shape: [2]
            )

            let decoderOutputs = try decoder.run(
                withInputs: [
                    "image_embeddings": embedding,
                    "point_coords": pointCoords,
                    "point_labels": pointLabels,
                    "mask_input": maskInput,
                    "has_mask_input": hasMaskInput,
                    "orig_im_size": originalSize
                ],
                outputNames: nil,
                runOptions: nil
            )
            guard let maskValue = decoderOutputs.values.first else { return nil }
            let maskData = try maskValue.tensorData()
            let maskValues = maskData.withUnsafeBytes { raw in
                Array(raw.bindMemory(to: Float.self))
            }
            return render(maskValues: maskValues, source: sourceCGImage, prep: prep)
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

    private func render(maskValues: [Float], source: CGImage, prep: Prep) -> UIImage? {
        let width = source.width
        let height = source.height
        guard !maskValues.isEmpty, let sourcePixels = rgbaBitmap(source, width: width, height: height) else { return nil }
        let maskSide = inputSize
        guard maskValues.count >= maskSide * maskSide else { return nil }

        func maskValue(x: Int, y: Int) -> Float {
            maskValues[y * maskSide + x]
        }
        func maskCoordinate(x: Int, y: Int) -> (Int, Int) {
            let modelX = CGFloat(x) * prep.scale + CGFloat(prep.offsetX)
            let modelY = CGFloat(y) * prep.scale + CGFloat(prep.offsetY)
            return (
                min(max(Int(modelX / CGFloat(inputSize) * CGFloat(maskSide)), 0), maskSide - 1),
                min(max(Int(modelY / CGFloat(inputSize) * CGFloat(maskSide)), 0), maskSide - 1)
            )
        }

        var minX = width
        var minY = height
        var maxX = 0
        var maxY = 0
        for y in 0..<height {
            for x in 0..<width {
                let (mx, my) = maskCoordinate(x: x, y: y)
                if maskValue(x: mx, y: my) > threshold {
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
        destination.assign(from: output, count: output.count)
        guard let result = context.makeImage() else { return nil }
        return UIImage(cgImage: result, scale: 1, orientation: .up)
    }

    private func makeTensor(environment: ORTEnv, values: [Float], shape: [Int]) throws -> ORTValue {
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
        context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        let pointer = data.assumingMemoryBound(to: UInt8.self)
        return Array(UnsafeBufferPointer(start: pointer, count: width * height * 4))
    }
}
