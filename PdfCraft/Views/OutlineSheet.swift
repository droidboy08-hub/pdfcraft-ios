import SwiftUI

struct OutlineNode: Identifiable {
    let id = UUID()
    let title: String
    let pageIndex: Int?
    let children: [OutlineNode]
}

enum OutlineTree {
    /// The engine returns bookmarks flattened in reading order. Level 0 is the top.
    static func build(_ entries: [OutlineEntry]) -> [OutlineNode] {
        guard let root = entries.map(\.level).min() else { return [] }
        var index = 0
        func read(level: UInt32) -> [OutlineNode] {
            var nodes: [OutlineNode] = []
            while index < entries.count, entries[index].level == level {
                let entry = entries[index]
                index += 1
                let children = read(level: level + 1)
                let title = entry.title.trimmingCharacters(in: .whitespacesAndNewlines)
                let page = entry.page.map { Int($0) }
                nodes.append(
                    OutlineNode(
                        title: title.isEmpty ? "Untitled" : title,
                        pageIndex: page,
                        children: children
                    )
                )
            }
            return nodes
        }
        return read(level: root)
    }
}

struct OutlineSheet: View {
    let docID: UInt64
    let onPick: (Int) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var nodes: [OutlineNode] = []
    @State private var loaded = false
    @State private var failed = false

    var body: some View {
        NavigationStack {
            Group {
                if !loaded {
                    ProgressView()
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else if failed {
                    ContentUnavailableView(
                        "Contents unavailable",
                        systemImage: "list.bullet",
                        description: Text("Laidfolio could not read the table of contents.")
                    )
                } else if nodes.isEmpty {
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
            .task {
                do {
                    let entries = try await EngineHub.shared.outline(doc: docID)
                    nodes = OutlineTree.build(entries)
                    loaded = true
                } catch {
                    failed = true
                    loaded = true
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
