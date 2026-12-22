import PDFKit
import SwiftUI

struct OutlineNode: Identifiable {
    let id = UUID()
    let title: String
    let pageIndex: Int?
    let children: [OutlineNode]
}

enum OutlineTree {
    static func build(_ document: PDFDocument) -> [OutlineNode] {
        guard let root = document.outlineRoot else { return [] }
        return children(of: root, in: document)
    }

    private static func children(of outline: PDFOutline, in document: PDFDocument) -> [OutlineNode] {
        var nodes: [OutlineNode] = []
        for index in 0..<outline.numberOfChildren {
            guard let child = outline.child(at: index) else { continue }
            let trimmed = child.label?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            nodes.append(
                OutlineNode(
                    title: trimmed.isEmpty ? "Untitled" : trimmed,
                    pageIndex: pageIndex(of: child, in: document),
                    children: children(of: child, in: document)
                )
            )
        }
        return nodes
    }

    private static func pageIndex(of outline: PDFOutline, in document: PDFDocument) -> Int? {
        guard let page = outline.destination?.page else { return nil }
        let index = document.index(for: page)
        guard index != NSNotFound, index >= 0, index < document.pageCount else { return nil }
        return index
    }
}

struct OutlineSheet: View {
    let nodes: [OutlineNode]
    let onPick: (Int) -> Void

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Group {
                if nodes.isEmpty {
                    ContentUnavailableView(
                        "No contents",
                        systemImage: "list.bullet",
                        description: Text("This PDF has no table of contents.")
                    )
                } else {
                    List {
                        ForEach(nodes) { node in
                            OutlineRow(node: node) { page in
                                onPick(page)
                                dismiss()
                            }
                        }
                    }
                    .listStyle(.plain)
                }
            }
            .navigationTitle("Contents")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }
}

private struct OutlineRow: View {
    let node: OutlineNode
    let onPick: (Int) -> Void

    var body: some View {
        if node.children.isEmpty {
            pageButton
        } else {
            DisclosureGroup {
                ForEach(node.children) { child in
                    OutlineRow(node: child, onPick: onPick)
                }
            } label: {
                HStack {
                    Text(node.title)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                    Spacer(minLength: 8)
                    if let pageIndex = node.pageIndex {
                        Text("\(pageIndex + 1)")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                            .monospacedDigit()
                    }
                }
                .contentShape(Rectangle())
                .onTapGesture {
                    if let pageIndex = node.pageIndex {
                        onPick(pageIndex)
                    }
                }
            }
        }
    }

    private var pageButton: some View {
        Button {
            if let pageIndex = node.pageIndex {
                onPick(pageIndex)
            }
        } label: {
            HStack {
                Text(node.title)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                Spacer(minLength: 8)
                if let pageIndex = node.pageIndex {
                    Text("\(pageIndex + 1)")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                }
            }
        }
        .disabled(node.pageIndex == nil)
    }
}
