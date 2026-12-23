import SwiftUI
import UIKit

struct PagesSheet: View {
    let docID: UInt64
    let pages: [PageInfo]
    let currentIndex: Int
    let onPick: (Int) -> Void

    @Environment(\.dismiss) private var dismiss

    private let columns = [GridItem(.adaptive(minimum: 108), spacing: 16)]

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVGrid(columns: columns, spacing: 16) {
                    ForEach(pages.indices, id: \.self) { index in
                        Button {
                            onPick(index)
                            dismiss()
                        } label: {
                            PageThumb(
                                docID: docID,
                                page: pages[index],
                                index: index,
                                selected: index == currentIndex
                            )
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Page \(index + 1)")
                    }
                }
                .padding()
            }
            .navigationTitle("Pages")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }
}

private struct PageThumb: View {
    let docID: UInt64
    let page: PageInfo
    let index: Int
    let selected: Bool

    @State private var image: UIImage?

    var body: some View {
        VStack(spacing: 6) {
            ZStack {
                RoundedRectangle(cornerRadius: 6)
                    .fill(Color.secondary.opacity(0.15))
                if let image {
                    Image(uiImage: image)
                        .resizable()
                        .aspectRatio(contentMode: .fit)
                } else {
                    ProgressView()
                }
            }
            .frame(height: 148)
            .overlay {
                RoundedRectangle(cornerRadius: 6)
                    .stroke(selected ? Color.accentColor : Color.clear, lineWidth: 3)
            }
            Text(page.label.isEmpty ? "\(index + 1)" : page.label)
                .font(.caption)
                .monospacedDigit()
                .foregroundStyle(selected ? Color.accentColor : Color.secondary)
                .lineLimit(1)
        }
        .task {
            guard image == nil else { return }
            let scale = EngineRaster.scale(page: page, viewWidth: 140, displayScale: 2)
            guard let rendered = try? await EngineHub.shared.render(doc: docID, page: index, scale: scale),
                  let cg = EngineRaster.image(from: rendered, night: false)
            else { return }
            image = UIImage(cgImage: cg)
        }
    }
}
