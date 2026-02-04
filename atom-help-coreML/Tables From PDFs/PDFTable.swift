//
//  PDFTable.swift
//  atom-help-coreML
//
//  Created by Gowtham, Namuru on 23/01/26.
//

import Foundation
import PDFKit

class PDFTableFinder {
    static func getTableData() -> [PDFFile: [DetectedTable]] {
        var allTables = [PDFFile: [DetectedTable]]()
        let detector = PDFTableDetector()

        for file in PDFFile.allCases {
            guard let pdfURL = Bundle.main.url(forResource: file.rawValue, withExtension: "pdf"), let doc = PDFDocument(url: pdfURL) else {
                print("Failed to load PDF file")
                continue
            }

            for i in 0..<doc.pageCount {
                guard let page = doc.page(at: i) else {
                    continue
                }
                let tables = detector.detectTables(on: page)
                
                if let values = allTables[file] {
                    allTables[file] = values + tables
                } else {
                    allTables[file] = tables
                }
            }
        }
        return allTables
    }
}
