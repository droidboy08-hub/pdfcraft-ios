import CoreGraphics
import Foundation

/// The PDF itself goes through the Rust engine (`MobileSession`): open, pixels, text, links, outline, and tools.
/// SwiftUI keeps the library, the file picker, sharing, and the toolbars.
/// Night mode is not an engine render. It is the same inverted-grey treatment the Android app applies to those pixels.
/// A phone service is used when the engine has no equivalent, and it is given the engine's data. Read aloud will speak
/// `readingBlocks` with the iOS voice. The engine does not include an iOS voice.
enum EngineOpenError: Error {
    case needsPassword
    case wrongPassword
    case message(String)

    static func wrap(_ error: Error) -> EngineOpenError {
        guard let mobile = error as? MobileError else {
            let text = error.localizedDescription.trimmingCharacters(in: .whitespacesAndNewlines)
            return .message(text.isEmpty ? "Laidfolio could not open this PDF." : text)
        }
        switch mobile {
        case .NeedsPassword:
            return .needsPassword
        case .WrongPassword:
            return .wrongPassword
        case .Command(let message), .Open(let message), .Render(let message), .NoDocument(let message):
            let trimmed = message.trimmingCharacters(in: .whitespacesAndNewlines)
            return .message(trimmed.isEmpty ? "Laidfolio could not open this PDF." : trimmed)
        }
    }
}

/// One engine session for the process. Calls that block run off the main thread.
/// Commands stay in order. Page renders may run alongside them, which is what the engine allows.
final class EngineHub: @unchecked Sendable {
    static let shared = EngineHub()

    static var version: String { engineVersion() }

    private let session = MobileSession()
    private let commands = DispatchQueue(label: "app.laidfolio.engine.commands")
    private let renders = DispatchQueue(label: "app.laidfolio.engine.renders", attributes: .concurrent)

    private init() {}

    func open(path: String, password: String?) async throws -> DocumentInfo {
        try await run(on: commands) {
            try self.session.`open`(path: path, password: password)
        }
    }

    func close(doc: UInt64) {
        commands.sync {
            try? session.close(doc: doc, discardChanges: true)
        }
    }

    func outline(doc: UInt64) async throws -> [OutlineEntry] {
        try await run(on: commands) {
            try self.session.outline(doc: doc)
        }
    }

    func links(doc: UInt64, page: Int) async throws -> [LinkInfo] {
        try await run(on: renders) {
            try self.session.links(doc: doc, page: UInt32(page))
        }
    }

    func find(doc: UInt64, page: Int, query: String) async throws -> [SearchHit] {
        try await run(on: renders) {
            try self.session.findInPage(
                doc: doc,
                page: UInt32(page),
                query: query,
                caseSensitive: false,
                wholeWords: false
            )
        }
    }

    func render(doc: UInt64, page: Int, scale: Float) async throws -> RenderedImage {
        try await run(on: renders) {
            try self.session.renderPage(doc: doc, page: UInt32(page), scale: scale, tile: nil)
        }
    }

    /// The word under a point in page space (top-left origin), for a long press.
    func word(doc: UInt64, page: Int, x: Float, y: Float) async throws -> String? {
        try await run(on: commands) {
            guard let range = try self.session.wordAt(doc: doc, page: UInt32(page), x: x, y: y, slop: 8) else {
                return nil
            }
            let text = try self.session.textOf(doc: doc, range: range).trimmingCharacters(in: .whitespacesAndNewlines)
            return text.isEmpty ? nil : text
        }
    }

    /// A headless tool, the same names and JSON as the Android app (`comment_add`, `form_fill`, …). Pages in the JSON are 1-based.
    func execute(name: String, argsJSON: String) async throws -> String {
        try await run(on: commands) {
            try self.session.execute(name: name, argsJson: argsJSON)
        }
    }

    private func run<T>(on queue: DispatchQueue, _ body: @escaping () throws -> T) async throws -> T {
        try await withCheckedThrowingContinuation { continuation in
            queue.async {
                do {
                    continuation.resume(returning: try body())
                } catch {
                    continuation.resume(throwing: EngineOpenError.wrap(error))
                }
            }
        }
    }
}

enum EngineRaster {
    /// Premultiplied RGBA8, bytes in R, G, B, A order, which is what `renderPage` returns.
    static func image(from rendered: RenderedImage, night: Bool) -> CGImage? {
        let width = Int(rendered.width)
        let height = Int(rendered.height)
        guard width > 0, height > 0 else { return nil }
        let count = width * height * 4
        guard rendered.rgba.count >= count else { return nil }
        var bytes = [UInt8](rendered.rgba.prefix(count))
        if night {
            var index = 0
            while index + 3 < count {
                let red = Int(bytes[index])
                let green = Int(bytes[index + 1])
                let blue = Int(bytes[index + 2])
                let grey = UInt8(clamping: 255 - (red + green + blue) / 3)
                bytes[index] = grey
                bytes[index + 1] = grey
                bytes[index + 2] = grey
                index += 4
            }
        }
        let data = Data(bytes)
        guard let provider = CGDataProvider(data: data as CFData) else { return nil }
        let info = CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue)
            .union(.byteOrder32Big)
        return CGImage(
            width: width,
            height: height,
            bitsPerComponent: 8,
            bitsPerPixel: 32,
            bytesPerRow: width * 4,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: info,
            provider: provider,
            decode: nil,
            shouldInterpolate: true,
            intent: .defaultIntent
        )
    }

    static func rects(from flat: [Float]) -> [CGRect] {
        var rects: [CGRect] = []
        var index = 0
        while index + 3 < flat.count {
            let x0 = CGFloat(flat[index])
            let y0 = CGFloat(flat[index + 1])
            let x1 = CGFloat(flat[index + 2])
            let y1 = CGFloat(flat[index + 3])
            rects.append(
                CGRect(x: min(x0, x1), y: min(y0, y1), width: abs(x1 - x0), height: abs(y1 - y0))
            )
            index += 4
        }
        return rects
    }

    /// Device pixels per PDF point, capped so one page stays a finite bitmap.
    static func scale(page: PageInfo, viewWidth: CGFloat, displayScale: CGFloat) -> Float {
        let pageWidth = CGFloat(page.width)
        guard pageWidth > 1, viewWidth > 1 else { return 1 }
        var scale = Float(viewWidth / pageWidth * max(displayScale, 1))
        let maxSide: Float = 2000
        let wide = page.width * scale
        let high = page.height * scale
        let side = max(wide, high)
        if side > maxSide, side > 0 {
            scale *= maxSide / side
        }
        return max(scale, 0.05)
    }
}
