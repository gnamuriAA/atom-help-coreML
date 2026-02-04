//
//  RAGGenerationModel.swift
//  atom-help-coreML
//
//  Created by Gowtham, Namuru on 07/01/26.
//

import Foundation
import SwiftData
import SwiftUI

final class RAGGenerationModel: ObservableObject {
    // 1. Data Preparation
    //   a.Load and preprocess your documents get text.
    // 2. splitting text into chunks
    // 3. Indexing chunks with embeddings
    // 4. Implementing Retrieval-Augmented Generation (RAG)
    
    private var modelContext: ModelContext?
    @Published var extractedPDFPageText: [PDFPageText] = []
    private let azureClient: EmbeddingsProvider
    private let localEmbedding: EmbeddingsProvider
    
    init() {
        azureClient = AzureOpenAIEmbeddingsClient(endpoint: AzureConfiguration.url!, deployment: AzureConfiguration.embeddingDeployment, apiKey: AzureConfiguration.apiKey, apiVersion: AzureConfiguration.apiVersion)
        localEmbedding = NaturalLanguageEmbedding()
    }

    @MainActor
    func generateEmbeddings(dimensions: String = "1536", progress: @escaping (DetailedEmbeddingProgress) -> Void) async throws {
        // We will receive [PDFPageText]
        extractedPDFPageText = PDFTextExtractionModel().extractTextWithPDFKit()
        
        // Generate chunks for all PDFs
        var chunks = [PDFChunk]()
        for pdfName in PDFFile.allCases {
            let extractedPagesForPDF = extractedPDFPageText.filter { $0.pdfName == pdfName.rawValue }

            let generatedChunks = ChunkGenerator().chunkPages(docName: pdfName.rawValue, pages: extractedPagesForPDF)
            chunks.append(contentsOf: generatedChunks)
        }
        
        // Build Client and generate embeddings for chunks
        guard let azureURL = AzureConfiguration.url else {
            return
        }
        // Create Azure client
        let client = NaturalLanguageEmbedding()
//        let client = AzureOpenAIEmbeddingsClient(endpoint: azureURL, deployment: AzureConfiguration.embeddingDeployment, apiKey: AzureConfiguration.apiKey, apiVersion: AzureConfiguration.apiVersion)
        
        // Indexer which generates Embeddings and we will store them to the SwiftData
        guard let modelContext else {
            throw NSError(domain: "RAGGenerationModel", code: 1, userInfo: [NSLocalizedDescriptionKey: "ModelContext is not available"])
        }
        let indexer = ChunkEmbeddingIndexer(client: client, modelContext: modelContext)
        try await indexer.index(chunks: chunks, dim: dimensions, onProgress: progress)
    }

    func configureContext(context: ModelContext) {
        self.modelContext = context
    }
}

enum AzureConfiguration {
    static let url: URL? = URL(string: "https://aa-genai-train-foundry.openai.azure.com/")
    static let embeddingDeployment = "text-embedding-3-small"
    static let apiKey: String = ""
    static let apiVersion: String = "2024-02-01"

    static let chatApiVersion = "2024-12-01-preview"
    static let chatURL: URL? = URL(string: "https://aa-genai-train-foundry.cognitiveservices.azure.com/")
    static let chatDeploymentModel = "gpt-4o"
}
