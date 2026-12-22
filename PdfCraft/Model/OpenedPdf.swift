import Combine
import Foundation
import PDFKit

enum Pref {
    static let night = "nightMode"
    static let layout = "pageLayout"
}

enum PageLayout: String, CaseIterable, Identifiable {
    case continuous
    case single
    case twoPages

    var id: String { rawValue }

    var title: String {
        switch self {
        case .continuous: "Continuous"
        case .single: "Single page"
        case .twoPages: "Two pages"
        }
    }

    var pdfMode: PDFDisplayMode {
        switch self {
        case .continuous: .singlePageContinuous
        case .single: .singlePage
        case .twoPages: .twoUpContinuous
        }
    }

    static func stored() -> PageLayout {
        let raw = UserDefaults.standard.string(forKey: Pref.layout) ?? PageLayout.continuous.rawValue
        return PageLayout(rawValue: raw) ?? .continuous
    }

    func save() {
        UserDefaults.standard.set(rawValue, forKey: Pref.layout)
    }
}

/// Keeps a security-scoped URL readable for as long as a document is open.
final class ScopeHold {
    let url: URL
    private let needsStop: Bool
    private var stopped = false

    init(url: URL) {
        self.url = url
        needsStop = url.startAccessingSecurityScopedResource()
    }

    func stop() {
        guard needsStop, !stopped else { return }
        stopped = true
        url.stopAccessingSecurityScopedResource()
    }

    deinit {
        stop()
    }
}

@MainActor
final class OpenedPdf: ObservableObject, Identifiable {
    let id = UUID()
    let recentID: UUID
    let document: PDFDocument
    let name: String
    let byteCount: Int64
    let isLocalCopy: Bool
    /// Retained so a security-scoped file stays readable while the document is open.
    private let scope: ScopeHold

    @Published var pageIndex: Int
    @Published var nightMode: Bool
    @Published var layout: PageLayout

    var url: URL { scope.url }

    var title: String {
        let base = (name as NSString).deletingPathExtension
        return base.isEmpty ? name : base
    }

    init(
        recentID: UUID,
        document: PDFDocument,
        name: String,
        byteCount: Int64,
        isLocalCopy: Bool,
        scope: ScopeHold,
        pageIndex: Int
    ) {
        self.recentID = recentID
        self.document = document
        self.name = name
        self.byteCount = byteCount
        self.isLocalCopy = isLocalCopy
        self.scope = scope
        self.pageIndex = pageIndex
        nightMode = UserDefaults.standard.bool(forKey: Pref.night)
        layout = PageLayout.stored()
    }
}
