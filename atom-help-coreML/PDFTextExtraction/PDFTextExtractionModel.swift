//
//  PDFTextExtractionModel.swift
//  atom-help-coreML
//
//  Created by Gowtham, Namuru on 07/01/26.
//

import Combine
import PDFKit

struct PDFPageText {
    let pageNumber: Int
    let text: String
}

class PDFTextExtractionModel: ObservableObject {
    @Published  var pages: [PDFPageText] = []

    func extractTextWithPDFKit() {
        guard let pdfURL = Bundle.main.url(forResource: "pin_change", withExtension: "pdf"), let doc = PDFDocument(url: pdfURL) else {
            print("Failed to load PDF file")
            return
        }

        for i in 0..<doc.pageCount {
            let text = doc.page(at: i)?.string ?? ""
            let trimmedText = text.trimmingCharacters(in: .whitespacesAndNewlines)
            
            if !trimmedText.isEmpty {
                pages.append(.init(pageNumber: i + 1, text: trimmedText))
            }
        }
    }
}
