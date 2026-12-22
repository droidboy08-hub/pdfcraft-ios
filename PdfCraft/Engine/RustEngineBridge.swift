import Foundation

/// Reading in this target goes through PDFKit (`OpenedPdf`).
///
/// PdfCraft for Android calls the Rust engine through UniFFI `MobileSession`:
/// `open`, `render_page`, `find_in_page`, `page_plain_text`, the outline helpers,
/// and `execute` for tools such as `comment_add` and `form_fill`.
/// `scripts/build-rust-engine.sh` builds that library on macOS. This Xcode
/// target does not link it, so the app builds with Xcode alone.
enum RustEngineBridge {
    static let isLinked = false
    static let rendererName = "Apple PDFKit"
    static let upstreamRepository = "https://github.com/bearcraft-studios/pdfcraft-android"
    static let engineRepository = "https://github.com/storytold/pdfcraft"
}
