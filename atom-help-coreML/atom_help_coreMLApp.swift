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
    var body: some Scene {
        WindowGroup {
            NavigationStack {
                ContentView(model: viewModel)
            }
        }
        .modelContainer(for: ChunkRecord.self)
    }
}

final class RAGViewModel: ObservableObject {
    @Published var pages: [PDFPageText] = []
    @Published var selectedChoice: String? = Choice.localEmbeddingAndLLM.rawValue
    private var ragGenerationModel: RAGGenerationModel = RAGGenerationModel()
    private var cancellable = Set<AnyCancellable>()
    private(set) var embeddingClient: EmbeddingsProvider
    private(set) var azureChatProvider: ChatProvider
    private(set) var localChatProvider: ChatProvider
    private(set) var qaService: QAService?
    private(set) var modelContext: ModelContext?
    
    init() {
//        embeddingClient = AzureOpenAIEmbeddingsClient(endpoint: AzureConfiguration.url!, deployment: AzureConfiguration.embeddingDeployment, apiKey: AzureConfiguration.apiKey, apiVersion: AzureConfiguration.apiVersion)
        embeddingClient = NaturalLanguageEmbedding()
        azureChatProvider = AzureChatClient(endpoint: AzureConfiguration.chatURL!, deployment: AzureConfiguration.chatDeploymentModel, apiKey: AzureConfiguration.apiKey, apiVersion: AzureConfiguration.chatApiVersion)
        localChatProvider = OnDeviceLLMClient(instruction: PromptBuilder.systemPrompt())
        ragGenerationModel.$extractedPDFPageText
            .sink { [weak self] receivedPage in
                self?.pages = receivedPage
            }
            .store(in: &cancellable)
    }

    func configureContext(modelContext: ModelContext) {
        ragGenerationModel.configureContext(context: modelContext)
        qaService = QAService(modelContext: modelContext, embeddingsClient: embeddingClient)
        self.modelContext = modelContext
    }

    func deleteSavedData() throws {
        guard let modelContext else {
            return
        }

        try modelContext.delete(model: ChunkRecord.self)
    }
    
    @MainActor
    func generateChunksAndStoreEmbeddings(selectedDoc: String? = nil, dims: String, progress: @escaping (DetailedEmbeddingProgress) -> Void ) async throws {
        if !(try hasAlreadyGeneratedEmbeddings(for: dims, selectedDoc: selectedDoc)) {
            print("There are no generated embeddings for the selected document \(selectedDoc) for dimensions \(dims). Generating now...")
            try await ragGenerationModel.generateEmbeddings(dimensions: dims, with: Choice(rawValue: selectedChoice!)!, progress: progress)
        }
    }

    func hasAlreadyGeneratedEmbeddings(for dims: String, selectedDoc: String?) throws -> Bool {
        guard let modelContext else {
            return false
        }
        let predicate: Predicate<ChunkRecord>?
        if let selectedDoc {
            predicate = #Predicate { $0.embeddings != nil && $0.embeddingDim != nil && $0.docName == selectedDoc && dims == $0.dimension }
        } else {
            predicate = #Predicate { $0.embeddings != nil && $0.embeddingDim != nil && dims == $0.dimension }
        }
        
        let desc = FetchDescriptor<ChunkRecord>(predicate: predicate)
        
        let all = try modelContext.fetch(desc)
        guard !all.isEmpty else { return false }
        return true
    }

}
