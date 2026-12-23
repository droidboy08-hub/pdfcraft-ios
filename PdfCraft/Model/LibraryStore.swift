import Combine
import Foundation

struct RecentDocument: Codable, Identifiable {
    var id: UUID
    var name: String
    var fingerprint: String
    var bookmarkData: Data
    var ownedCopyPath: String?
    var lastOpened: Date
    var lastPageIndex: Int
    var pageCount: Int
    var byteCount: Int64
    var starred: Bool
    var isEncrypted: Bool

    var displayTitle: String {
        let base = (name as NSString).deletingPathExtension
        return base.isEmpty ? name : base
    }
}

struct LockedFile: Identifiable {
    let id = UUID()
    let name: String
}

@MainActor
final class LibraryStore: ObservableObject {
    @Published private(set) var recents: [RecentDocument] = []
    @Published var opened: OpenedPdf?
    @Published var errorMessage: String?
    @Published var lockedFile: LockedFile?
    @Published var passwordMessage: String?

    private let fileURL: URL
    private var pending: PendingOpen?
    private var openToken = UUID()
    private var saveTask: Task<Void, Never>?

    init() {
        let folder = Self.supportFolder()
        fileURL = folder.appendingPathComponent("library.json")
        load()
    }

    func openPicked(_ url: URL) {
        errorMessage = nil
        ingest(url: url, displayName: url.lastPathComponent, ownedCopyPath: nil, recentID: nil, fingerprint: nil)
    }

    func openIncoming(_ url: URL) {
        errorMessage = nil
        if url.pathComponents.contains("Inbox") {
            importInbox(url)
            return
        }
        ingest(url: url, displayName: url.lastPathComponent, ownedCopyPath: nil, recentID: nil, fingerprint: nil)
    }

    func openRecent(_ item: RecentDocument) {
        errorMessage = nil
        if !item.bookmarkData.isEmpty {
            var stale = false
            do {
                let url = try URL(
                    resolvingBookmarkData: item.bookmarkData,
                    options: [],
                    relativeTo: nil,
                    bookmarkDataIsStale: &stale
                )
                ingest(
                    url: url,
                    displayName: item.name,
                    ownedCopyPath: item.ownedCopyPath,
                    recentID: item.id,
                    fingerprint: item.fingerprint
                )
            } catch {
                errorMessage = "“\(item.displayTitle)” could not be opened. It may have moved."
            }
            return
        }
        if let path = item.ownedCopyPath {
            ingest(
                url: URL(fileURLWithPath: path),
                displayName: item.name,
                ownedCopyPath: path,
                recentID: item.id,
                fingerprint: item.fingerprint
            )
            return
        }
        errorMessage = "“\(item.displayTitle)” has no saved location."
    }

    func submitPassword(_ password: String) {
        guard let current = pending else { return }
        let token = openToken
        Task {
            await self.beginOpen(
                token: token,
                prepared: current.prepared,
                name: current.name,
                fingerprint: current.fingerprint,
                bytes: current.bytes,
                recentID: current.recentID,
                password: password
            )
        }
    }

    func cancelPassword() {
        // A password attempt still running sees the new token and closes whatever it opened.
        openToken = UUID()
        pending = nil
        lockedFile = nil
        passwordMessage = nil
    }

    /// Called when the password sheet closes, including a swipe to dismiss.
    func passwordSheetDismissed() {
        if pending != nil {
            cancelPassword()
        }
    }

    func close() {
        saveTask?.cancel()
        if let opened, let index = recents.firstIndex(where: { $0.id == opened.recentID }) {
            recents[index].lastPageIndex = opened.pageIndex
            recents[index].lastOpened = Date()
            recents.sort { $0.lastOpened > $1.lastOpened }
            writeLibrary()
        }
        opened = nil
    }

    func remember(_ opened: OpenedPdf) {
        guard let index = recents.firstIndex(where: { $0.id == opened.recentID }) else { return }
        guard recents[index].lastPageIndex != opened.pageIndex else { return }
        recents[index].lastPageIndex = opened.pageIndex
        saveTask?.cancel()
        saveTask = Task { @MainActor in
            try? await Task.sleep(nanoseconds: 400_000_000)
            guard !Task.isCancelled else { return }
            self.writeLibrary()
        }
    }

    func toggleStar(id: UUID) {
        guard let index = recents.firstIndex(where: { $0.id == id }) else { return }
        recents[index].starred.toggle()
        writeLibrary()
    }

    func remove(id: UUID) {
        guard let item = recents.first(where: { $0.id == id }) else { return }
        if opened?.recentID == id {
            opened = nil
        }
        deleteOwnedCopy(item)
        recents.removeAll { $0.id == id }
        writeLibrary()
    }

    private func importInbox(_ url: URL) {
        let scope = ScopeHold(url: url)
        let name = url.lastPathComponent.isEmpty ? "Document.pdf" : url.lastPathComponent
        let fingerprint = fingerprint(of: url)
        do {
            let copy = try makeCopy(of: url)
            scope.stop()
            ingest(
                url: copy,
                displayName: name,
                ownedCopyPath: copy.path,
                recentID: nil,
                fingerprint: fingerprint
            )
        } catch {
            scope.stop()
            errorMessage = "Laidfolio could not import “\(name)”."
        }
    }

    private func ingest(
        url: URL,
        displayName: String,
        ownedCopyPath: String?,
        recentID: UUID?,
        fingerprint: String?
    ) {
        let name = displayName.isEmpty ? "Document.pdf" : displayName
        let sourceScope = ScopeHold(url: url)
        let fp = fingerprint ?? self.fingerprint(of: url)
        let bytes = fileBytes(url)

        let prepared: PreparedFile
        do {
            prepared = try prepare(source: url, sourceScope: sourceScope, ownedCopyPath: ownedCopyPath)
        } catch {
            sourceScope.stop()
            errorMessage = "Laidfolio could not keep a copy of “\(name)”."
            return
        }

        let token = UUID()
        openToken = token
        pending = nil
        lockedFile = nil
        Task {
            await self.beginOpen(
                token: token,
                prepared: prepared,
                name: name,
                fingerprint: fp,
                bytes: bytes,
                recentID: recentID,
                password: nil
            )
        }
    }

    private func beginOpen(
        token: UUID,
        prepared: PreparedFile,
        name: String,
        fingerprint: String,
        bytes: Int64,
        recentID: UUID?,
        password: String?
    ) async {
        let openedInfo: DocumentInfo
        do {
            openedInfo = try await EngineHub.shared.open(path: prepared.url.path, password: password)
        } catch let error as EngineOpenError {
            guard token == openToken else {
                prepared.scope.stop()
                return
            }
            switch error {
            case .needsPassword:
                pending = PendingOpen(
                    prepared: prepared,
                    name: name,
                    fingerprint: fingerprint,
                    bytes: bytes,
                    recentID: recentID
                )
                passwordMessage = nil
                lockedFile = LockedFile(name: (name as NSString).deletingPathExtension)
            case .wrongPassword:
                passwordMessage = "That password did not unlock this PDF."
            case .message(let message):
                prepared.scope.stop()
                pending = nil
                lockedFile = nil
                errorMessage = message
            }
            return
        } catch {
            guard token == openToken else {
                prepared.scope.stop()
                return
            }
            prepared.scope.stop()
            pending = nil
            lockedFile = nil
            errorMessage = "“\(name)” is not a PDF Laidfolio can read."
            return
        }

        guard token == openToken else {
            EngineHub.shared.close(doc: openedInfo.id)
            prepared.scope.stop()
            return
        }

        let pendingOpen = PendingOpen(
            prepared: prepared,
            name: name,
            fingerprint: fingerprint,
            bytes: bytes,
            recentID: recentID
        )
        passwordMessage = nil
        lockedFile = nil
        finish(pendingOpen, info: openedInfo)
        pending = nil
    }

    private func finish(_ pendingOpen: PendingOpen, info: DocumentInfo) {
        let count = info.pages.count
        let savedPage = savedPageIndex(for: pendingOpen)
        let pageIndex = count == 0 ? 0 : min(max(0, savedPage), count - 1)
        let recentID = upsert(pendingOpen, pageCount: count, encrypted: info.encrypted)

        opened = OpenedPdf(
            recentID: recentID,
            info: info,
            name: pendingOpen.name,
            byteCount: pendingOpen.bytes,
            isLocalCopy: pendingOpen.prepared.ownedCopyPath != nil,
            scope: pendingOpen.prepared.scope,
            pageIndex: pageIndex
        )
    }

    private func savedPageIndex(for pendingOpen: PendingOpen) -> Int {
        if let recentID = pendingOpen.recentID, let existing = recents.first(where: { $0.id == recentID }) {
            return existing.lastPageIndex
        }
        if let existing = recents.first(where: { $0.fingerprint == pendingOpen.fingerprint }) {
            return existing.lastPageIndex
        }
        return 0
    }

    private func upsert(_ pendingOpen: PendingOpen, pageCount: Int, encrypted: Bool) -> UUID {
        let match = recents.firstIndex { $0.id == pendingOpen.recentID }
            ?? recents.firstIndex { $0.fingerprint == pendingOpen.fingerprint }
        if let match {
            let id = recents[match].id
            let previousCopy = recents[match].ownedCopyPath
            recents[match].name = pendingOpen.name
            recents[match].fingerprint = pendingOpen.fingerprint
            recents[match].bookmarkData = pendingOpen.prepared.bookmarkData
            recents[match].ownedCopyPath = pendingOpen.prepared.ownedCopyPath
            recents[match].lastOpened = Date()
            recents[match].pageCount = pageCount
            recents[match].byteCount = pendingOpen.bytes
            recents[match].isEncrypted = encrypted
            if previousCopy != pendingOpen.prepared.ownedCopyPath {
                deleteOwnedCopy(path: previousCopy)
            }
            recents.sort { $0.lastOpened > $1.lastOpened }
            writeLibrary()
            return id
        }

        let item = RecentDocument(
            id: UUID(),
            name: pendingOpen.name,
            fingerprint: pendingOpen.fingerprint,
            bookmarkData: pendingOpen.prepared.bookmarkData,
            ownedCopyPath: pendingOpen.prepared.ownedCopyPath,
            lastOpened: Date(),
            lastPageIndex: 0,
            pageCount: pageCount,
            byteCount: pendingOpen.bytes,
            starred: false,
            isEncrypted: encrypted
        )
        recents.insert(item, at: 0)
        capRecents()
        writeLibrary()
        return item.id
    }

    private func prepare(source: URL, sourceScope: ScopeHold, ownedCopyPath: String?) throws -> PreparedFile {
        if let data = makeBookmark(source) {
            return PreparedFile(url: source, scope: sourceScope, bookmarkData: data, ownedCopyPath: ownedCopyPath)
        }
        if ownedCopyPath != nil {
            return PreparedFile(url: source, scope: sourceScope, bookmarkData: Data(), ownedCopyPath: ownedCopyPath)
        }
        let copy = try makeCopy(of: source)
        sourceScope.stop()
        let copyScope = ScopeHold(url: copy)
        let data = makeBookmark(copy) ?? Data()
        return PreparedFile(url: copy, scope: copyScope, bookmarkData: data, ownedCopyPath: copy.path)
    }

    private func makeBookmark(_ url: URL) -> Data? {
        if let data = try? url.bookmarkData(options: .minimalBookmark, includingResourceValuesForKeys: nil, relativeTo: nil) {
            return data
        }
        return try? url.bookmarkData(options: [], includingResourceValuesForKeys: nil, relativeTo: nil)
    }

    private func makeCopy(of url: URL) throws -> URL {
        let directory = fileURL.deletingLastPathComponent().appendingPathComponent("Imports", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        var name = url.lastPathComponent
        if name.isEmpty { name = "Document.pdf" }
        let destination = directory.appendingPathComponent("\(UUID().uuidString)-\(name)")
        try FileManager.default.copyItem(at: url, to: destination)
        return destination
    }

    private func fingerprint(of url: URL) -> String {
        let bytes = fileBytes(url)
        let folder = url.deletingLastPathComponent().lastPathComponent
        return "\(folder)/\(url.lastPathComponent)|\(bytes)"
    }

    private func fileBytes(_ url: URL) -> Int64 {
        let values = try? url.resourceValues(forKeys: [.fileSizeKey])
        return Int64(values?.fileSize ?? 0)
    }

    private func capRecents() {
        let openID = opened?.recentID
        let ranked = recents.sorted { lhs, rhs in
            if lhs.starred != rhs.starred { return lhs.starred && !rhs.starred }
            return lhs.lastOpened > rhs.lastOpened
        }
        var keep: [RecentDocument] = []
        var otherCount = 0
        var dropped: [RecentDocument] = []
        for item in ranked {
            let keepForStar = item.starred
            let keepForOpen = item.id == openID
            if keepForStar || keepForOpen || otherCount < 100 {
                if !item.starred { otherCount += 1 }
                keep.append(item)
            } else {
                dropped.append(item)
            }
        }
        for item in dropped {
            deleteOwnedCopy(item)
        }
        recents = keep.sorted { $0.lastOpened > $1.lastOpened }
    }

    private func deleteOwnedCopy(_ item: RecentDocument) {
        deleteOwnedCopy(path: item.ownedCopyPath)
    }

    private func deleteOwnedCopy(path: String?) {
        guard let path, path.contains("/Laidfolio/Imports/") else { return }
        try? FileManager.default.removeItem(atPath: path)
    }

    private func load() {
        guard let data = try? Data(contentsOf: fileURL) else { return }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        do {
            recents = try decoder.decode([RecentDocument].self, from: data)
            recents.sort { $0.lastOpened > $1.lastOpened }
        } catch {
            recents = []
            let bad = fileURL.deletingLastPathComponent().appendingPathComponent("library.json.bad")
            try? FileManager.default.removeItem(at: bad)
            try? FileManager.default.moveItem(at: fileURL, to: bad)
        }
    }

    private func writeLibrary() {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        guard let data = try? encoder.encode(recents) else { return }
        try? data.write(to: fileURL, options: .atomic)
    }

    private static func supportFolder() -> URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSTemporaryDirectory())
        let folder = base.appendingPathComponent("Laidfolio", isDirectory: true)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder
    }
}

private struct PreparedFile {
    let url: URL
    let scope: ScopeHold
    let bookmarkData: Data
    let ownedCopyPath: String?
}

private struct PendingOpen {
    let prepared: PreparedFile
    let name: String
    let fingerprint: String
    let bytes: Int64
    let recentID: UUID?
}
