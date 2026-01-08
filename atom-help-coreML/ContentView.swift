//
//  ContentView.swift
//  atom-help-coreML
//
//  Created by Gowtham, Namuru on 07/01/26.
//

import SwiftUI

struct ContentView: View {
    @ObservedObject var model: RAGViewModel
    @Environment(\.modelContext) var modelContext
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
                        await model.generateChunksAndStoreEmbeddings()
                    }
                } label: {
                    Text("Load Data!")
                }
            }
        }
    }
}
