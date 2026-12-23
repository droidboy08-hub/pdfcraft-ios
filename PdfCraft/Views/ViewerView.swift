import SwiftUI

struct ViewerView: View {
    @ObservedObject var opened: OpenedPdf
    @EnvironmentObject private var library: LibraryStore

    @State private var showFind = false
    @State private var query = ""
    @State private var hits: [FindHit] = []
    @State private var hitIndex = 0
    @State private var didSearch = false
    @State private var showOutline = false
    @State private var showPages = false
    @State private var showInfo = false
    @State private var showJump = false
    @State private var jumpText = ""
    @State private var copiedNote: String?
    @State private var searchTask: Task<Void, Never>?

    var body: some View {
        let count = opened.pageCount
        VStack(spacing: 0) {
            topBar
            ZStack(alignment: .bottom) {
                EngineReader(opened: opened, hits: hits, hitIndex: hitIndex) { text in
                    copiedNote = "Copied “\(text)”"
                }
                if let copiedNote {
                    Text(copiedNote)
                        .font(.footnote)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .background(.ultraThinMaterial, in: Capsule())
                        .padding(.bottom, 8)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            bottomBar(pageCount: count)
        }
        .background(Color(uiColor: .systemBackground))
        .preferredColorScheme(opened.nightMode ? .dark : nil)
        .onChange(of: opened.pageIndex) { _, _ in
            library.remember(opened)
        }
        .onChange(of: opened.nightMode) { _, newValue in
            UserDefaults.standard.set(newValue, forKey: Pref.night)
        }
        .onChange(of: opened.layout) { _, newValue in
            newValue.save()
        }
        .onChange(of: copiedNote) { _, note in
            guard note != nil else { return }
            Task {
                try? await Task.sleep(nanoseconds: 1_200_000_000)
                copiedNote = nil
            }
        }
        .onDisappear {
            searchTask?.cancel()
            library.remember(opened)
        }
        .sheet(isPresented: $showOutline) {
            OutlineSheet(docID: opened.docID) { page in
                opened.pageIndex = page
            }
        }
        .sheet(isPresented: $showPages) {
            PagesSheet(docID: opened.docID, pages: opened.info.pages, currentIndex: opened.pageIndex) { page in
                opened.pageIndex = page
            }
        }
        .sheet(isPresented: $showInfo) {
            DocumentInfoSheet(opened: opened)
        }
        .alert("Go to page", isPresented: $showJump) {
            TextField("Page number", text: $jumpText)
                .keyboardType(.numberPad)
            Button("Go") { jump() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Enter a page from 1 to \(max(count, 1)).")
        }
    }

    private var topBar: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                Button {
                    library.close()
                } label: {
                    Image(systemName: "chevron.backward")
                }
                .accessibilityLabel("Back")

                Text(opened.title)
                    .font(.headline)
                    .lineLimit(1)
                    .frame(maxWidth: .infinity, alignment: .leading)

                Button {
                    showFind.toggle()
                    if !showFind { clearSearch() }
                } label: {
                    Image(systemName: "magnifyingglass")
                }
                .accessibilityLabel("Find")

                ShareLink(item: opened.url) {
                    Image(systemName: "square.and.arrow.up")
                }
                .accessibilityLabel("Share")

                Menu {
                    Button {
                        showOutline = true
                    } label: {
                        Label("Contents", systemImage: "list.bullet")
                    }
                    Button {
                        showPages = true
                    } label: {
                        Label("Pages", systemImage: "square.grid.2x2")
                    }
                    Button {
                        jumpText = "\(opened.pageIndex + 1)"
                        showJump = true
                    } label: {
                        Label("Go to page", systemImage: "number")
                    }
                    Toggle("Night mode", isOn: $opened.nightMode)
                    Picker("Layout", selection: $opened.layout) {
                        ForEach(PageLayout.allCases) { layout in
                            Text(layout.title).tag(layout)
                        }
                    }
                    Button {
                        showInfo = true
                    } label: {
                        Label("Document info", systemImage: "info.circle")
                    }
                } label: {
                    Image(systemName: "ellipsis.circle")
                }
                .accessibilityLabel("More")
            }
            .padding(.horizontal)
            .padding(.vertical, 10)

            if showFind {
                findBar
                    .padding(.horizontal)
                    .padding(.bottom, 10)
            }
        }
        .background(.ultraThinMaterial)
    }

    private var findBar: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                TextField("Find in document", text: $query)
                    .textFieldStyle(.roundedBorder)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .submitLabel(.search)
                    .onSubmit(runSearch)
                Button("Find", action: runSearch)
                    .buttonStyle(.borderedProminent)
                    .disabled(query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
            if didSearch {
                HStack {
                    Text(hits.isEmpty ? "No matches" : "\(hitIndex + 1) of \(hits.count)")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                    Spacer()
                    Button {
                        step(-1)
                    } label: {
                        Image(systemName: "chevron.up")
                    }
                    .accessibilityLabel("Previous match")
                    Button {
                        step(1)
                    } label: {
                        Image(systemName: "chevron.down")
                    }
                    .accessibilityLabel("Next match")
                }
                .disabled(hits.isEmpty)
            }
        }
    }

    private func bottomBar(pageCount: Int) -> some View {
        HStack(spacing: 12) {
            Text(pageLabel(pageCount: pageCount))
                .font(.subheadline)
                .monospacedDigit()
                .frame(minWidth: 72, alignment: .leading)
            if pageCount > 1 {
                Slider(
                    value: Binding(
                        get: { Double(opened.pageIndex) },
                        set: { opened.pageIndex = Int($0.rounded()) }
                    ),
                    in: 0...Double(pageCount - 1),
                    step: 1
                )
                .accessibilityLabel("Page")
            }
            Button {
                showPages = true
            } label: {
                Image(systemName: "square.grid.2x2")
            }
            .accessibilityLabel("Pages")
            .disabled(pageCount == 0)
        }
        .padding(.horizontal)
        .padding(.vertical, 10)
        .background(.ultraThinMaterial)
    }

    private func pageLabel(pageCount: Int) -> String {
        guard pageCount > 0 else { return "No pages" }
        let index = min(opened.pageIndex, pageCount - 1)
        let label = opened.info.pages[index].label
        if label.isEmpty || label == "\(index + 1)" {
            return "\(index + 1) of \(pageCount)"
        }
        return "\(label) · \(index + 1) of \(pageCount)"
    }

    private func runSearch() {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        didSearch = true
        searchTask?.cancel()
        guard !trimmed.isEmpty else {
            hits = []
            hitIndex = 0
            return
        }
        let doc = opened.docID
        let count = opened.pageCount
        searchTask = Task {
            var found: [FindHit] = []
            for page in 0..<count {
                if Task.isCancelled { return }
                let pageHits = (try? await EngineHub.shared.find(doc: doc, page: page, query: trimmed)) ?? []
                for hit in pageHits {
                    found.append(FindHit(page: page, rects: EngineRaster.rects(from: hit.rects)))
                }
            }
            if Task.isCancelled { return }
            hits = found
            hitIndex = 0
            if let first = found.first {
                opened.pageIndex = first.page
            }
        }
    }

    private func step(_ delta: Int) {
        guard !hits.isEmpty else { return }
        hitIndex = (hitIndex + delta + hits.count) % hits.count
        opened.pageIndex = hits[hitIndex].page
    }

    private func clearSearch() {
        searchTask?.cancel()
        query = ""
        hits = []
        hitIndex = 0
        didSearch = false
    }

    private func jump() {
        guard let number = Int(jumpText), opened.pageCount > 0 else { return }
        let clamped = min(max(number, 1), opened.pageCount)
        opened.pageIndex = clamped - 1
    }
}

private struct DocumentInfoSheet: View {
    let opened: OpenedPdf
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                if let title = text(opened.info.title) {
                    LabeledContent("Title", value: title)
                }
                if let author = text(opened.info.author) {
                    LabeledContent("Author", value: author)
                }
                LabeledContent("File", value: opened.name)
                LabeledContent("Pages", value: "\(opened.pageCount)")
                LabeledContent("PDF", value: opened.info.pdfVersion)
                LabeledContent("Encrypted", value: opened.info.encrypted ? "Yes" : "No")
                if opened.byteCount > 0 {
                    LabeledContent(
                        "Size",
                        value: ByteCountFormatter.string(fromByteCount: opened.byteCount, countStyle: .file)
                    )
                }
                if let reason = text(opened.info.readOnlyReason) {
                    LabeledContent("Editing", value: reason)
                }
                if opened.isLocalCopy {
                    Text("This file is a copy stored in Laidfolio. Deleting it from the library removes that copy.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
            .navigationTitle("Document")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
        .presentationDetents([.medium, .large])
    }

    private func text(_ value: String?) -> String? {
        guard let value else { return nil }
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }
}
