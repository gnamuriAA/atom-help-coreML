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
    @StateObject private var embedProgress = GlobalEmbeddingProgressViewModel()

    var body: some View {
        VStack {
            if let qaService = model.qaService {
                if embedProgress.isVisible, let progress = embedProgress.progress {
                    Group {
                        Spacer()
                        EmbeddingProgressBanner(progress: progress)
                            .transition(.move(edge: .top).combined(with: .opacity))
                        Spacer()
                    }
                } else {
                    NavigationStack {
                        ChatView(qaService: qaService)
                            .environmentObject(embedProgress)
                    }
                }
            } else {
                Text("Failed to load chat service")
            }

            if model.pages.isEmpty {
                Button {
                    Task {
                        try await model.generateChunksAndStoreEmbeddings { progress in
                            embedProgress.update(progress)
                        }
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
                    try await model.generateChunksAndStoreEmbeddings { progress in
                        embedProgress.update(progress)
                    }
                } catch {
                    embedProgress.update(DetailedEmbeddingProgress(phase: .failed, completed: 0, total: 0, docName: error.localizedDescription, pageNumber: nil, chunkIndexOnPage: nil, batchStart: nil, batchEnd: nil, batchSize: nil))
                }
            }
        }
    }
}
