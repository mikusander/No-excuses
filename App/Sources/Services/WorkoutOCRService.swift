import Foundation
import ImageIO
import UIKit
import Vision

/// Servizio OCR 100% locale e offline basato su Apple `Vision` (`VNRecognizeTextRequest`).
enum WorkoutOCRService {
    enum OCRError: LocalizedError {
        case invalidImage
        case noTextFound

        var errorDescription: String? {
            switch self {
            case .invalidImage:
                return "Immagine non valida per la lettura OCR."
            case .noTextFound:
                return "Nessun testo leggibile rilevato nell'immagine."
            }
        }
    }

    static func combineRecognizedPages(_ pages: [String]) -> String {
        pages
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
            .joined(separator: "\n")
    }

    static func recognizeText(
        dataList: [Data],
        onProgress: (@MainActor (_ current: Int, _ total: Int) -> Void)? = nil
    ) async throws -> String {
        guard !dataList.isEmpty else {
            throw OCRError.invalidImage
        }
        var pages: [String] = []
        let total = dataList.count
        for (index, data) in dataList.enumerated() {
            if let onProgress {
                await onProgress(index + 1, total)
            }
            if let text = try? await recognizeText(data: data) {
                pages.append(text)
            }
        }
        let combined = combineRecognizedPages(pages)
        guard !combined.isEmpty else {
            throw OCRError.noTextFound
        }
        return combined
    }

    static func recognizeText(
        from images: [UIImage],
        onProgress: (@MainActor (_ current: Int, _ total: Int) -> Void)? = nil
    ) async throws -> String {
        guard !images.isEmpty else {
            throw OCRError.invalidImage
        }
        var pages: [String] = []
        let total = images.count
        for (index, image) in images.enumerated() {
            if let onProgress {
                await onProgress(index + 1, total)
            }
            if let text = try? await recognizeText(from: image) {
                pages.append(text)
            }
        }
        let combined = combineRecognizedPages(pages)
        guard !combined.isEmpty else {
            throw OCRError.noTextFound
        }
        return combined
    }

    static func recognizeText(data: Data) async throws -> String {
        let image = try await Task.detached(priority: .userInitiated) {
            let options: [CFString: Any] = [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceCreateThumbnailWithTransform: true,
                kCGImageSourceThumbnailMaxPixelSize: 2800,
            ]
            guard let source = CGImageSourceCreateWithData(data as CFData, nil),
                let scaled = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
            else {
                throw OCRError.invalidImage
            }
            return scaled
        }.value
        return try await recognizeText(from: UIImage(cgImage: image))
    }

    static func recognizeText(from image: UIImage) async throws -> String {
        guard let cgImage = image.cgImage else {
            throw OCRError.invalidImage
        }
        let orientation = CGImagePropertyOrientation(image.imageOrientation)

        return try await Task.detached(priority: .userInitiated) {
            let request = VNRecognizeTextRequest()
            request.recognitionLevel = .accurate
            request.recognitionLanguages = ["it-IT", "en-US"]
            request.usesLanguageCorrection = true

            let handler = VNImageRequestHandler(cgImage: cgImage, orientation: orientation, options: [:])
            try handler.perform([request])

            let observations = request.results ?? []
            guard !observations.isEmpty else {
                throw OCRError.noTextFound
            }

            let structured = reconstructMulticolumnLines(from: observations)
            let trimmed = structured.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else {
                throw OCRError.noTextFound
            }
            return trimmed
        }.value
    }

    /// Ricostruisce le righe da tabelle / layout multicolonna ordinando prima per Y (alto→basso) e poi per X (sinistra→destra).
    private static func reconstructMulticolumnLines(from observations: [VNRecognizedTextObservation]) -> String {
        struct TextBox {
            let text: String
            let minX: CGFloat
            let midY: CGFloat
            let height: CGFloat
        }

        let boxes: [TextBox] = observations.compactMap { obs in
            guard let candidate = obs.topCandidates(1).first else { return nil }
            let text = candidate.string.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !text.isEmpty else { return nil }
            let bb = obs.boundingBox
            return TextBox(text: text, minX: bb.minX, midY: bb.midY, height: bb.height)
        }

        let sortedTopDown = boxes.sorted { $0.midY > $1.midY }
        var rows: [(anchorY: CGFloat, maxHeight: CGFloat, items: [TextBox])] = []

        for box in sortedTopDown {
            if let rowIdx = rows.firstIndex(where: { row in
                let tolerance = max(0.018, max(row.maxHeight, box.height) * 0.65)
                return abs(box.midY - row.anchorY) <= tolerance
            }) {
                rows[rowIdx].items.append(box)
                rows[rowIdx].maxHeight = max(rows[rowIdx].maxHeight, box.height)
            } else {
                rows.append((anchorY: box.midY, maxHeight: box.height, items: [box]))
            }
        }

        let lines =
            rows
            .sorted { $0.anchorY > $1.anchorY }
            .map { row in
                row.items
                    .sorted { $0.minX < $1.minX }
                    .map(\.text)
                    .joined(separator: " ")
            }

        return lines.joined(separator: "\n")
    }
}

extension CGImagePropertyOrientation {
    fileprivate init(_ uiOrientation: UIImage.Orientation) {
        switch uiOrientation {
        case .up: self = .up
        case .upMirrored: self = .upMirrored
        case .down: self = .down
        case .downMirrored: self = .downMirrored
        case .left: self = .left
        case .leftMirrored: self = .leftMirrored
        case .right: self = .right
        case .rightMirrored: self = .rightMirrored
        @unknown default: self = .up
        }
    }
}
