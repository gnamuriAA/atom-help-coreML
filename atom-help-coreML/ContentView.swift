//
//  ContentView.swift
//  atom-help-coreML
//
//  Created by Gowtham, Namuru on 07/01/26.
//

import SwiftUI

struct ContentView: View {
    @StateObject var model = PDFTextExtractionModel()
    var body: some View {
        VStack {
            List(model.pages, id: \.pageNumber) { page in
                HStack {
                    Text("Page \(page.pageNumber):")

                    Text(page.text)
                        .bold()
                }
            }
            Button {
                model.extractTextWithPDFKit()
            } label: {
                Text("Load Data!")
            }
        }
    }
}

#Preview {
    ContentView()
}
