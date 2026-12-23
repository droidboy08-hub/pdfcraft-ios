import Combine
import Foundation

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
    let info: DocumentInfo
    let name: String
    let byteCount: Int64
    let isLocalCopy: Bool
    /// Retained so a security-scoped file stays readable while the engine has the document open.
    private let scope: ScopeHold

    @Published var pageIndex: Int
    @Published var nightMode: Bool
    @Published var layout: PageLayout

    var url: URL { scope.url }
    var docID: UInt64 { info.id }
    var pageCount: Int { info.pages.count }

    var title: String {
        let base = (name as NSString).deletingPathExtension
        return base.isEmpty ? name : base
    }

    init(
        recentID: UUID,
        info: DocumentInfo,
        name: String,
        byteCount: Int64,
        isLocalCopy: Bool,
        scope: ScopeHold,
        pageIndex: Int
    ) {
        self.recentID = recentID
        self.info = info
        self.name = name
        self.byteCount = byteCount
        self.isLocalCopy = isLocalCopy
        self.scope = scope
        self.pageIndex = pageIndex
        nightMode = UserDefaults.standard.bool(forKey: Pref.night)
        layout = PageLayout.stored()
    }

    deinit {
        let doc = info.id
        EngineHub.shared.close(doc: doc)
    }
}
