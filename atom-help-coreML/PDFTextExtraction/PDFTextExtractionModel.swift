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
    let pdfName: String
}

enum PDFFile: String, CaseIterable {
    case pin_change
    case ipad_accessories
    case wifi_set_up
}

enum Status {
    case notStarted
    case inProgress
    case completed
}

class PDFTextExtractionModel: ObservableObject {
    @Published var pages: [PDFPageText] = []
    @Published var status: Status = .notStarted
    let pdfFiles = [PDFFile.pin_change, PDFFile.ipad_accessories, PDFFile.wifi_set_up]

    @discardableResult
    func extractTextWithPDFKit() -> [PDFPageText] {
        guard status == .notStarted else {
            return pages
        }
        status = .inProgress
        pages = []
        for file in pdfFiles {
            guard let pdfURL = Bundle.main.url(forResource: file.rawValue, withExtension: "pdf"), let doc = PDFDocument(url: pdfURL) else {
                print("Failed to load PDF file")
                return []
            }

            for i in 0..<doc.pageCount {
                let text = doc.page(at: i)?.string ?? ""
                let trimmedText = text.trimmingCharacters(in: .whitespacesAndNewlines)
                
                if !trimmedText.isEmpty {
                    pages.append(.init(pageNumber: i + 1, text: trimmedText, pdfName: file.rawValue))
                }
            }
        }
        status = .completed
        return pages
    }
}
