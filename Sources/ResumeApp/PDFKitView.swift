import AppKit
import PDFKit
import SwiftUI

struct PDFKitView: NSViewRepresentable {
    let data: Data

    final class Coordinator {
        var lastData: Data?
    }

    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    func makeNSView(context: Context) -> PDFView {
        let view = PDFView()
        view.autoScales = true
        view.displayMode = .singlePageContinuous
        view.displayDirection = .vertical
        view.displaysPageBreaks = true
        view.backgroundColor = .windowBackgroundColor
        view.pageShadowsEnabled = true
        view.document = PDFDocument(data: data)
        context.coordinator.lastData = data
        return view
    }

    func updateNSView(_ view: PDFView, context: Context) {
        guard context.coordinator.lastData != data else { return }
        view.document = PDFDocument(data: data)
        view.autoScales = true
        context.coordinator.lastData = data
    }
}
