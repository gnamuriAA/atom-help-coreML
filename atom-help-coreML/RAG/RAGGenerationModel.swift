//
//  RAGGenerationModel.swift
//  atom-help-coreML
//
//  Created by Gowtham, Namuru on 07/01/26.
//

import Foundation
import SwiftData

final class RAGGenerationModel {
    // 1. Data Preparation
    //   a.Load and preprocess your documents get text.
    // 2. splitting text into chunks
    // 3. Indexing chunks with embeddings
    // 4. Implementing Retrieval-Augmented Generation (RAG)
    
    private let modelContext: ModelContext
    init(modelContext: ModelContext) {
        self.modelContext = modelContext
    }

    func generateEmbeddings() async throws {
        // We will receive [PDFPageText]
        let extractedPDFPageText = PDFTextExtractionModel().extractTextWithPDFKit()
        
        // Generate chunks for all PDFs
        var chunks = [PDFChunk]()
        for pdfName in PDFFile.allCases {
            let extractedPagesForPDF = extractedPDFPageText.filter { $0.pdfName == pdfName.rawValue }

            let generatedChunks = ChunkGenerator().chunkPages(docName: pdfName.rawValue, pages: extractedPagesForPDF)
            chunks.append(contentsOf: generatedChunks)
        }
        
        // Build Client and generate embeddings for chunks
        guard let azureURL = URL(string: "https://aa-genai-train-foundry.openai.azure.com/") else {
            return
        }
        // Create Azure client
        let client = AzureOpenAIEmbeddingsClient(endpoint: azureURL, deployment: "text-embedding-3-small", apiKey: "", apiVersion: "2024-02-01")
        
        // Indexer which generates Embeddings and we will store them to the SwiftData
        let indexer = ChunkEmbeddingIndexer(client: client, modelContext: modelContext)
        try await indexer.index(chunks: chunks)
    }
}
