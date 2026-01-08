//
//  ContentView.swift
//  atom-help-coreML
//
//  Created by Gowtham, Namuru on 07/01/26.
//

import SwiftUI

struct ContentView: View {
    @ObservedObject var model: PDFTextExtractionModel
    var body: some View {
        VStack {
            List(model.pages, id: \.text) { page in
                HStack {
                    Text("\(page.pdfName) \(page.pageNumber):")

                    Text(page.text)
                        .bold()
                }
            }

            if model.pages.isEmpty {
                Button {
                    model.extractTextWithPDFKit()
                } label: {
                    Text("Load Data!")
                }
            }
        }
    }
}
