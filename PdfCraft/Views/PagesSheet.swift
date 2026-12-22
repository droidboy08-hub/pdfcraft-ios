import PDFKit
import SwiftUI
import UIKit

struct PagesSheet: View {
    let document: PDFDocument
    let currentIndex: Int
    let onPick: (Int) -> Void

    @Environment(\.dismiss) private var dismiss

    private let columns = [GridItem(.adaptive(minimum: 108), spacing: 16)]

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVGrid(columns: columns, spacing: 16) {
                    ForEach(0..<document.pageCount, id: \.self) { index in
                        Button {
                            onPick(index)
                            dismiss()
                        } label: {
                            PageThumb(document: document, index: index, selected: index == currentIndex)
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
    let document: PDFDocument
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
                }
            }
            .frame(height: 148)
            .overlay {
                RoundedRectangle(cornerRadius: 6)
                    .stroke(selected ? Color.accentColor : Color.clear, lineWidth: 3)
            }
            Text("\(index + 1)")
                .font(.caption)
                .monospacedDigit()
                .foregroundStyle(selected ? Color.accentColor : Color.secondary)
        }
        .task {
            guard image == nil, let page = document.page(at: index) else { return }
            image = page.thumbnail(of: CGSize(width: 180, height: 240), for: .cropBox)
        }
    }
}
