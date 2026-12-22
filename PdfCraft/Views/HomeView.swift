import SwiftUI
import UniformTypeIdentifiers

private enum LibraryFilter: String, CaseIterable, Identifiable {
    case recent
    case starred

    var id: String { rawValue }

    var title: String {
        switch self {
        case .recent: "Recent"
        case .starred: "Starred"
        }
    }
}

struct HomeView: View {
    @EnvironmentObject private var library: LibraryStore

    @AppStorage(Pref.night) private var nightMode = false
    @AppStorage(Pref.layout) private var layoutRaw = PageLayout.continuous.rawValue

    @State private var showImporter = false
    @State private var filter = LibraryFilter.recent
    @State private var libraryQuery = ""

    var body: some View {
        NavigationStack {
            Group {
                if library.recents.isEmpty {
                    emptyLibrary
                } else {
                    libraryBody
                }
            }
            .navigationTitle("Laidfolio")
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    NavigationLink {
                        AboutView()
                    } label: {
                        Image(systemName: "info.circle")
                    }
                    .accessibilityLabel("About")
                }
                ToolbarItemGroup(placement: .topBarTrailing) {
                    Menu {
                        Toggle("Night mode", isOn: $nightMode)
                        Picker("Layout", selection: $layoutRaw) {
                            ForEach(PageLayout.allCases) { layout in
                                Text(layout.title).tag(layout.rawValue)
                            }
                        }
                    } label: {
                        Image(systemName: "slider.horizontal.3")
                    }
                    .accessibilityLabel("Reading settings")

                    Button {
                        showImporter = true
                    } label: {
                        Image(systemName: "plus")
                    }
                    .accessibilityLabel("Open PDF")
                }
            }
            .fileImporter(isPresented: $showImporter, allowedContentTypes: [.pdf], allowsMultipleSelection: false) { result in
                switch result {
                case .success(let urls):
                    if let url = urls.first {
                        library.openPicked(url)
                    }
                case .failure(let error):
                    library.errorMessage = error.localizedDescription
                }
            }
            .alert(
                "Can't open PDF",
                isPresented: Binding(
                    get: { library.errorMessage != nil },
                    set: { if !$0 { library.errorMessage = nil } }
                )
            ) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(library.errorMessage ?? "")
            }
            .sheet(item: $library.lockedFile, onDismiss: { library.passwordSheetDismissed() }) { locked in
                PasswordSheet(
                    name: locked.name,
                    message: $library.passwordMessage,
                    onSubmit: library.submitPassword,
                    onCancel: library.cancelPassword
                )
            }
            .fullScreenCover(item: $library.opened) { opened in
                ViewerView(opened: opened)
            }
        }
    }

    private var emptyLibrary: some View {
        ContentUnavailableView {
            Label("No documents", systemImage: "doc.text")
        } description: {
            Text("Open a PDF from Files. It stays on this device.")
        } actions: {
            Button("Open PDF") { showImporter = true }
                .buttonStyle(.borderedProminent)
        }
    }

    private var libraryBody: some View {
        VStack(spacing: 0) {
            Picker("Library", selection: $filter) {
                ForEach(LibraryFilter.allCases) { item in
                    Text(item.title).tag(item)
                }
            }
            .pickerStyle(.segmented)
            .padding(.horizontal)
            .padding(.bottom, 8)

            if shown.isEmpty {
                if libraryQuery.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    ContentUnavailableView(
                        "No starred PDFs",
                        systemImage: "star",
                        description: Text("Swipe a document to the right to star it.")
                    )
                } else {
                    ContentUnavailableView.search(text: libraryQuery)
                }
            } else {
                List {
                    ForEach(shown) { item in
                        Button {
                            library.openRecent(item)
                        } label: {
                            RecentRow(item: item)
                        }
                        .foregroundStyle(.primary)
                        .swipeActions(edge: .leading) {
                            Button {
                                library.toggleStar(id: item.id)
                            } label: {
                                Label(item.starred ? "Unstar" : "Star", systemImage: "star")
                            }
                            .tint(.orange)
                        }
                        .swipeActions {
                            Button(role: .destructive) {
                                library.remove(id: item.id)
                            } label: {
                                Text(item.ownedCopyPath == nil ? "Remove" : "Delete")
                            }
                        }
                        .contextMenu {
                            Button {
                                library.toggleStar(id: item.id)
                            } label: {
                                Label(item.starred ? "Unstar" : "Star", systemImage: "star")
                            }
                            Button(role: .destructive) {
                                library.remove(id: item.id)
                            } label: {
                                Label(
                                    item.ownedCopyPath == nil ? "Remove from library" : "Delete copy",
                                    systemImage: "trash"
                                )
                            }
                        }
                    }
                }
                .listStyle(.plain)
            }
        }
        .searchable(text: $libraryQuery, prompt: "Search names")
    }

    private var shown: [RecentDocument] {
        let base: [RecentDocument]
        switch filter {
        case .recent:
            base = library.recents
        case .starred:
            base = library.recents.filter(\.starred)
        }
        let query = libraryQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        let matched = query.isEmpty
            ? base
            : base.filter {
                $0.name.localizedCaseInsensitiveContains(query)
                    || $0.displayTitle.localizedCaseInsensitiveContains(query)
            }
        return matched.sorted { $0.lastOpened > $1.lastOpened }
    }
}

private struct RecentRow: View {
    let item: RecentDocument

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: item.isEncrypted ? "lock.doc" : "doc.richtext")
                .font(.title2)
                .foregroundStyle(Color.accentColor)
                .frame(width: 32)
            VStack(alignment: .leading, spacing: 2) {
                Text(item.displayTitle)
                    .lineLimit(1)
                Text(subtitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            Spacer(minLength: 8)
            if item.starred {
                Image(systemName: "star.fill")
                    .foregroundStyle(.orange)
                    .accessibilityLabel("Starred")
            }
        }
        .padding(.vertical, 4)
    }

    private var subtitle: String {
        let pages = item.pageCount == 1 ? "1 page" : "\(item.pageCount) pages"
        let size = item.byteCount > 0
            ? ByteCountFormatter.string(fromByteCount: item.byteCount, countStyle: .file)
            : nil
        let place = item.pageCount > 0 ? "Page \(item.lastPageIndex + 1)" : nil
        let date = RelativeDateTimeFormatter().localizedString(for: item.lastOpened, relativeTo: Date())
        return [pages, size, place, date].compactMap { $0 }.joined(separator: " · ")
    }
}

private struct PasswordSheet: View {
    let name: String
    @Binding var message: String?
    let onSubmit: (String) -> Void
    let onCancel: () -> Void

    @State private var password = ""
    @FocusState private var focused: Bool

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    if let message {
                        Text(message)
                            .foregroundStyle(.red)
                    }
                    SecureField("Password", text: $password)
                        .focused($focused)
                        .onSubmit { onSubmit(password) }
                } footer: {
                    Text("“\(name)” asks for a password to open.")
                }
            }
            .navigationTitle("Locked PDF")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel", action: onCancel)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Open") { onSubmit(password) }
                }
            }
            .onAppear { focused = true }
        }
        .presentationDetents([.medium])
    }
}
