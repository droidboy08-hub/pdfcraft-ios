import PDFKit
import SwiftUI
import UIKit

struct PDFKitView: UIViewRepresentable {
    let document: PDFDocument
    @Binding var pageIndex: Int
    var layout: PageLayout
    var nightMode: Bool
    var highlights: [PDFSelection]
    var currentHit: PDFSelection?
    var highlightToken: Int

    func makeCoordinator() -> Coordinator {
        Coordinator(parent: self)
    }

    func makeUIView(context: Context) -> PDFView {
        let pdfView = PDFView()
        pdfView.displayDirection = .vertical
        pdfView.displaysPageBreaks = true
        pdfView.displayMode = layout.pdfMode
        pdfView.minScaleFactor = 0.5
        pdfView.maxScaleFactor = 8
        pdfView.autoScales = true
        pdfView.usePageViewController(false, withViewOptions: nil)
        pdfView.backgroundColor = nightMode ? .white : .secondarySystemBackground
        pdfView.pageShadowsEnabled = !nightMode
        pdfView.document = document
        if let page = document.page(at: pageIndex) {
            pdfView.go(to: page)
        }
        NotificationCenter.default.addObserver(
            context.coordinator,
            selector: #selector(Coordinator.pageChanged(_:)),
            name: .PDFViewPageChanged,
            object: pdfView
        )
        return pdfView
    }

    func updateUIView(_ pdfView: PDFView, context: Context) {
        context.coordinator.parent = self

        if pdfView.document !== document {
            pdfView.document = document
            pdfView.displayMode = layout.pdfMode
            pdfView.autoScales = true
            if let page = document.page(at: pageIndex) {
                pdfView.go(to: page)
            }
        } else if pdfView.displayMode != layout.pdfMode {
            pdfView.displayMode = layout.pdfMode
            pdfView.autoScales = true
        }

        pdfView.backgroundColor = nightMode ? .white : .secondarySystemBackground
        pdfView.pageShadowsEnabled = !nightMode

        var jumpedToHit = false
        if context.coordinator.highlightToken != highlightToken {
            context.coordinator.highlightToken = highlightToken
            pdfView.highlightedSelections = highlights
            if let currentHit {
                pdfView.setCurrentSelection(currentHit, animate: true)
                pdfView.go(to: currentHit)
                jumpedToHit = true
            } else {
                pdfView.clearSelection()
            }
        }

        if !jumpedToHit, let page = document.page(at: pageIndex), pdfView.currentPage != page {
            pdfView.go(to: page)
        }
    }

    static func dismantleUIView(_ pdfView: PDFView, coordinator: Coordinator) {
        NotificationCenter.default.removeObserver(coordinator, name: .PDFViewPageChanged, object: pdfView)
    }

    final class Coordinator: NSObject {
        var parent: PDFKitView
        var highlightToken: Int

        init(parent: PDFKitView) {
            self.parent = parent
            highlightToken = parent.highlightToken
        }

        @objc func pageChanged(_ notification: Notification) {
            guard let pdfView = notification.object as? PDFView,
                  let page = pdfView.currentPage,
                  let document = pdfView.document else { return }
            let index = document.index(for: page)
            guard index != parent.pageIndex else { return }
            parent.pageIndex = index
        }
    }
}
