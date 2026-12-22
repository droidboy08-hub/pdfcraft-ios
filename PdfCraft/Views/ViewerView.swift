import PDFKit
import SwiftUI

struct ViewerView: View {
    @ObservedObject var opened: OpenedPdf
    @EnvironmentObject private var library: LibraryStore

    @State private var showFind = false
    @State private var query = ""
    @State private var hits: [PDFSelection] = []
    @State private var hitIndex = 0
    @State private var didSearch = false
    @State private var highlightToken = 0
    @State private var showOutline = false
    @State private var showPages = false
    @State private var showInfo = false
    @State private var showJump = false
    @State private var jumpText = ""

    var body: some View {
        let count = opened.document.pageCount
        VStack(spacing: 0) {
            topBar
            Group {
                if count == 0 {
                    ContentUnavailableView(
                        "No pages",
                        systemImage: "doc",
                        description: Text("This PDF has no pages.")
                    )
                } else {
                    PDFKitView(
                        document: opened.document,
                        pageIndex: $opened.pageIndex,
                        layout: opened.layout,
                        nightMode: opened.nightMode,
                        highlights: hits,
                        currentHit: currentHit,
                        highlightToken: highlightToken
                    )
                    .modifier(NightInvert(enabled: opened.nightMode))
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
        .onDisappear {
            library.remember(opened)
        }
        .sheet(isPresented: $showOutline) {
            OutlineSheet(nodes: OutlineTree.build(opened.document)) { page in
                opened.pageIndex = page
            }
        }
        .sheet(isPresented: $showPages) {
            PagesSheet(document: opened.document, currentIndex: opened.pageIndex) { page in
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
            Text("Enter a page from 1 to \(max(opened.document.pageCount, 1)).")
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
        return "\(opened.pageIndex + 1) of \(pageCount)"
    }

    private var currentHit: PDFSelection? {
        guard hits.indices.contains(hitIndex) else { return nil }
        return hits[hitIndex]
    }

    private func runSearch() {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        didSearch = true
        guard !trimmed.isEmpty else {
            hits = []
            hitIndex = 0
            highlightToken += 1
            return
        }
        hits = opened.document.findString(trimmed, withOptions: .caseInsensitive)
        hitIndex = 0
        highlightToken += 1
    }

    private func step(_ delta: Int) {
        guard !hits.isEmpty else { return }
        hitIndex = (hitIndex + delta + hits.count) % hits.count
        highlightToken += 1
    }

    private func clearSearch() {
        query = ""
        hits = []
        hitIndex = 0
        didSearch = false
        highlightToken += 1
    }

    private func jump() {
        guard let number = Int(jumpText), opened.document.pageCount > 0 else { return }
        let clamped = min(max(number, 1), opened.document.pageCount)
        opened.pageIndex = clamped - 1
    }
}

private struct NightInvert: ViewModifier {
    var enabled: Bool

    @ViewBuilder
    func body(content: Content) -> some View {
        if enabled {
            content.colorInvert()
        } else {
            content
        }
    }
}

private struct DocumentInfoSheet: View {
    let opened: OpenedPdf
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                if let title = attribute(.titleAttribute) {
                    LabeledContent("Title", value: title)
                }
                if let author = attribute(.authorAttribute) {
                    LabeledContent("Author", value: author)
                }
                LabeledContent("File", value: opened.name)
                LabeledContent("Pages", value: "\(opened.document.pageCount)")
                LabeledContent(
                    "PDF",
                    value: "\(opened.document.majorVersion).\(opened.document.minorVersion)"
                )
                LabeledContent("Encrypted", value: opened.document.isEncrypted ? "Yes" : "No")
                if opened.byteCount > 0 {
                    LabeledContent(
                        "Size",
                        value: ByteCountFormatter.string(fromByteCount: opened.byteCount, countStyle: .file)
                    )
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

    private func attribute(_ key: PDFDocumentAttribute) -> String? {
        guard let value = opened.document.documentAttributes?[AnyHashable(key)] as? String else { return nil }
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }
}
