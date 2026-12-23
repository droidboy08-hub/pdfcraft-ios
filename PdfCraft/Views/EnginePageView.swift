import SwiftUI
import UIKit

struct FindHit: Identifiable {
    let id = UUID()
    let page: Int
    let rects: [CGRect]
}

struct EngineReader: View {
    @ObservedObject var opened: OpenedPdf
    let hits: [FindHit]
    let hitIndex: Int
    var onCopied: (String) -> Void

    @Environment(\.openURL) private var openURL
    @State private var zoom: CGFloat = 1
    @State private var pinch: CGFloat = 1

    var body: some View {
        GeometryReader { geo in
            let count = opened.pageCount
            Group {
                if count == 0 {
                    ContentUnavailableView(
                        "No pages",
                        systemImage: "doc",
                        description: Text("This PDF has no pages.")
                    )
                } else if opened.layout == .continuous {
                    ScrollView([.horizontal, .vertical]) {
                        continuous(count: count, contentWidth: geo.size.width * zoom)
                            .frame(minWidth: geo.size.width)
                            .scaleEffect(pinch, anchor: .topLeading)
                    }
                    .scrollPosition(id: pageBinding)
                    .scrollTargetBehavior(.viewAligned)
                } else if opened.layout == .twoPages {
                    scrolling(width: geo.size.width) {
                        spread(count: count, contentWidth: geo.size.width * zoom)
                    }
                } else {
                    scrolling(width: geo.size.width) {
                        page(min(opened.pageIndex, count - 1))
                            .frame(width: geo.size.width * zoom)
                            .padding(.vertical, 12)
                    }
                }
            }
        }
        .simultaneousGesture(pinchGesture)
    }

    /// The page layout is `width * zoom`. The pinch itself only scales the picture until the gesture ends,
    /// then the layout grows so the scroll view can pan across the larger page.
    private func scrolling<Content: View>(width: CGFloat, @ViewBuilder content: () -> Content) -> some View {
        ScrollView([.horizontal, .vertical]) {
            content()
                .frame(minWidth: width)
                .scaleEffect(pinch, anchor: .topLeading)
        }
    }

    private var pinchGesture: some Gesture {
        MagnificationGesture()
            .onChanged { value in
                pinch = value
            }
            .onEnded { value in
                zoom = min(max(zoom * value, 0.5), 8)
                pinch = 1
            }
    }

    private func continuous(count: Int, contentWidth: CGFloat) -> some View {
        LazyVStack(spacing: 12) {
            ForEach(0..<count, id: \.self) { index in
                page(index)
                    .frame(width: contentWidth)
                    .id(index)
            }
        }
        .padding(.vertical, 12)
        .frame(width: contentWidth, alignment: .top)
        .scrollTargetLayout()
    }

    private var pageBinding: Binding<Int?> {
        Binding(
            get: { opened.pageIndex },
            set: { if let page = $0 { opened.pageIndex = page } }
        )
    }

    private func spread(count: Int, contentWidth: CGFloat) -> some View {
        let first = min(opened.pageIndex - (opened.pageIndex % 2), count - 1)
        let pageWidth = max((contentWidth - 8) / 2, 1)
        return HStack(alignment: .top, spacing: 8) {
            page(first)
                .frame(width: pageWidth)
            if first + 1 < count {
                page(first + 1)
                    .frame(width: pageWidth)
            }
        }
        .padding(.vertical, 12)
        .frame(width: contentWidth, alignment: .top)
    }

    private func page(_ index: Int) -> some View {
        EnginePageView(
            docID: opened.docID,
            pageIndex: index,
            page: opened.info.pages[index],
            nightMode: opened.nightMode,
            zoom: zoom,
            highlights: highlights(on: index),
            onLink: { link in
                if let page = link.page {
                    opened.pageIndex = min(max(Int(page), 0), opened.pageCount - 1)
                } else if let uri = link.uri, let url = URL(string: uri) {
                    openURL(url)
                }
            },
            onCopied: onCopied
        )
    }

    private func highlights(on page: Int) -> [CGRect] {
        guard hits.indices.contains(hitIndex), hits[hitIndex].page == page else { return [] }
        return hits[hitIndex].rects
    }
}

struct EnginePageView: View {
    let docID: UInt64
    let pageIndex: Int
    let page: PageInfo
    let nightMode: Bool
    let zoom: CGFloat
    let highlights: [CGRect]
    var onLink: (LinkInfo) -> Void
    var onCopied: (String) -> Void

    @Environment(\.displayScale) private var displayScale
    @State private var image: UIImage?
    @State private var links: [LinkInfo] = []
    @State private var failed = false

    var body: some View {
        let aspect = CGFloat(page.width) / CGFloat(max(page.height, 1))
        Color.clear
            .aspectRatio(aspect, contentMode: .fit)
            .overlay {
                GeometryReader { geo in
                    ZStack {
                        Color(white: nightMode ? 0.12 : 0.94)
                        if let image {
                            Image(uiImage: image)
                                .resizable()
                                .interpolation(.high)
                                .frame(width: geo.size.width, height: geo.size.height)
                        } else if failed {
                            Text("This page could not be drawn.")
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                                .padding()
                        } else {
                            ProgressView()
                        }
                        highlightLayer(in: geo.size)
                    }
                    .contentShape(Rectangle())
                    .gesture(tap(in: geo.size))
                    .simultaneousGesture(press(in: geo.size))
                    .task(id: "\(loadKey)-\(Int(geo.size.width.rounded()))") {
                        await load(viewWidth: geo.size.width)
                    }
                }
            }
    }

    private var loadKey: String {
        "\(docID)-\(pageIndex)-\(nightMode)-\(zoom)"
    }

    private func highlightLayer(in size: CGSize) -> some View {
        Canvas { context, _ in
            for rect in highlights {
                let view = viewRect(rect, in: size)
                context.fill(Path(view), with: .color(.yellow.opacity(0.45)))
            }
        }
        .allowsHitTesting(false)
    }

    private func tap(in size: CGSize) -> some Gesture {
        SpatialTapGesture()
            .onEnded { value in
                let point = pagePoint(value.location, in: size)
                guard let link = links.first(where: { contains($0, point) }) else { return }
                onLink(link)
            }
    }

    private func press(in size: CGSize) -> some Gesture {
        LongPressGesture(minimumDuration: 0.45)
            .sequenced(before: DragGesture(minimumDistance: 0, coordinateSpace: .local))
            .onEnded { value in
                guard case .second(true, let drag) = value, let drag else { return }
                let point = pagePoint(drag.startLocation, in: size)
                Task {
                    guard let text = try? await EngineHub.shared.word(
                        doc: docID,
                        page: pageIndex,
                        x: Float(point.x),
                        y: Float(point.y)
                    ) else { return }
                    await MainActor.run {
                        UIPasteboard.general.string = text
                        onCopied(text)
                    }
                }
            }
    }

    private func load(viewWidth: CGFloat) async {
        failed = false
        let scale = EngineRaster.scale(
            page: page,
            viewWidth: viewWidth,
            displayScale: displayScale
        )
        do {
            async let rendered = EngineHub.shared.render(doc: docID, page: pageIndex, scale: scale)
            async let pageLinks = EngineHub.shared.links(doc: docID, page: pageIndex)
            let image = try await rendered
            let found = (try? await pageLinks) ?? []
            if Task.isCancelled { return }
            guard let cg = EngineRaster.image(from: image, night: nightMode) else {
                failed = true
                return
            }
            self.image = UIImage(cgImage: cg)
            links = found
        } catch {
            if Task.isCancelled { return }
            failed = true
        }
    }

    private func pagePoint(_ location: CGPoint, in size: CGSize) -> CGPoint {
        let width = max(size.width, 1)
        let height = max(size.height, 1)
        return CGPoint(
            x: location.x / width * CGFloat(page.width),
            y: location.y / height * CGFloat(page.height)
        )
    }

    private func viewRect(_ rect: CGRect, in size: CGSize) -> CGRect {
        let sx = size.width / CGFloat(max(page.width, 1))
        let sy = size.height / CGFloat(max(page.height, 1))
        return CGRect(x: rect.minX * sx, y: rect.minY * sy, width: rect.width * sx, height: rect.height * sy)
    }

    private func contains(_ link: LinkInfo, _ point: CGPoint) -> Bool {
        guard link.rect.count >= 4 else { return false }
        let x0 = CGFloat(link.rect[0])
        let y0 = CGFloat(link.rect[1])
        let x1 = CGFloat(link.rect[2])
        let y1 = CGFloat(link.rect[3])
        let rect = CGRect(x: min(x0, x1), y: min(y0, y1), width: abs(x1 - x0), height: abs(y1 - y0))
        return rect.insetBy(dx: -4, dy: -4).contains(point)
    }
}
