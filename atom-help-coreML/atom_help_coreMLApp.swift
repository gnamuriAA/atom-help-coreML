//
//  atom_help_coreMLApp.swift
//  atom-help-coreML
//
//  Created by Gowtham, Namuru on 07/01/26.
//

import SwiftUI

@main
struct atom_help_coreMLApp: App {
    @StateObject var dataExtractionModel = PDFTextExtractionModel()
    var body: some Scene {
        WindowGroup {
            ContentView(model: dataExtractionModel)
                .onAppear {
                    dataExtractionModel.extractTextWithPDFKit()
                }
        }
    }
}
