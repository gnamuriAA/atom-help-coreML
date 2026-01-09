//
//  PDFKitView.swift
//  atom-help-coreML
//
//  Created by Gowtham, Namuru on 09/01/26.
//

import SwiftUI
import PDFKit

struct PDFViewerScreen: View {
    let pdfURL: URL
    let title: String
    let initialPage: Int?   // 1-based

    var body: some View {
        PDFKitView(url: pdfURL, initialPage: initialPage)
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
    }
}

struct PDFKitView: UIViewRepresentable {
    let url: URL
    let initialPage: Int?

    func makeUIView(context: Context) -> PDFView {
        let view = PDFView()
        view.autoScales = true
        view.displayMode = .singlePageContinuous
        view.displayDirection = .vertical
        view.usePageViewController(true, withViewOptions: nil)
        return view
    }

    func updateUIView(_ uiView: PDFView, context: Context) {
        uiView.document = PDFDocument(url: url)

        if let initialPage,
           let doc = uiView.document,
           initialPage >= 1,
           initialPage <= doc.pageCount,
           let page = doc.page(at: initialPage - 1) {
            uiView.go(to: page)
        }
    }
}
