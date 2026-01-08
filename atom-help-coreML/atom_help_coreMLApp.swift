//
//  atom_help_coreMLApp.swift
//  atom-help-coreML
//
//  Created by Gowtham, Namuru on 07/01/26.
//

import SwiftUI
import SwiftData
import Combine

@main
struct atom_help_coreMLApp: App {
    @StateObject var viewModel = RAGViewModel()
    @Environment(\.modelContext) var modelContext
    var body: some Scene {
        WindowGroup {
            ContentView(model: viewModel)
                .onAppear {
                    viewModel.configureContext(modelContext: modelContext)
                    Task {
                        await viewModel.generateChunksAndStoreEmbeddings()
                    }
                }
        }
        .modelContainer(for: ChunkRecord.self)
    }
}


final class RAGViewModel: ObservableObject {
    @Published var pages: [PDFPageText] = []
    private var ragGenerationModel: RAGGenerationModel = RAGGenerationModel()
    private var cancellable = Set<AnyCancellable>()
    private(set) var embeddingClient: AzureOpenAIEmbeddingsClient
    private(set) var chatClient: AzureChatClient
    private(set) var qaService: QAService?
    
    init() {
        embeddingClient = AzureOpenAIEmbeddingsClient(endpoint: AzureConfiguration.url!, deployment: AzureConfiguration.embeddingDeployment, apiKey: AzureConfiguration.apiKey, apiVersion: AzureConfiguration.apiVersion)
        chatClient = AzureChatClient(endpoint: AzureConfiguration.url!, deployment: AzureConfiguration.embeddingDeployment, apiKey: AzureConfiguration.apiKey, apiVersion: AzureConfiguration.apiVersion)

        ragGenerationModel.$extractedPDFPageText
            .sink { [weak self] receivedPage in
                self?.pages = receivedPage
            }
            .store(in: &cancellable)
    }

    func configureContext(modelContext: ModelContext) {
        ragGenerationModel.configureContext(context: modelContext)
        qaService = QAService(modelContext: modelContext, embeddingsClient: embeddingClient, chatClient: chatClient)
    }
    
    @MainActor
    func generateChunksAndStoreEmbeddings() async {
        try! await ragGenerationModel.generateEmbeddings()
    }
}
