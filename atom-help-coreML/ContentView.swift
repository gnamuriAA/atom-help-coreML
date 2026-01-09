//
//  ContentView.swift
//  atom-help-coreML
//
//  Created by Gowtham, Namuru on 07/01/26.
//

import SwiftUI

struct ContentView: View {
    @ObservedObject var model: RAGViewModel
    @Environment(\.modelContext) private var modelContext
    var body: some View {
        VStack {
            if let qaService = model.qaService {
                NavigationStack {
                    ChatView(qaService: qaService)
                }
            } else {
                Text("Failed to load chat service")
            }

            if model.pages.isEmpty {
                Button {
                    Task {
                        try await model.generateChunksAndStoreEmbeddings()
                    }
                } label: {
                    Text("Load Data!")
                }
            }
        }
        .onAppear {
            model.configureContext(modelContext: modelContext)
            Task {
                do {
                    try await model.generateChunksAndStoreEmbeddings()
                } catch {
                    print("Failed with error: \(error)")
                }
            }
        }
    }
}
