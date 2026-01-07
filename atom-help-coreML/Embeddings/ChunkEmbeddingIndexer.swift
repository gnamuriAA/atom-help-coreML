//
//  ChunkEmbeddingIndexer.swift
//  atom-help-coreML
//
//  Created by Gowtham, Namuru on 07/01/26.
//

import Foundation
import SwiftData

final class ChunkEmbeddingIndexer {
    private let client: AzureOpenAIEmbeddingsClient
    private let modelContext: ModelContext

    init(client: AzureOpenAIEmbeddingsClient, modelContext: ModelContext) {
        self.client = client
        self.modelContext = modelContext
    }

    /// Insert chunks into SwiftData (without embeddings) then compute embeddings and update.
    
    func index(chunks: [PDFChunk],
               batchSize: Int = 16,
               maxTextChars: Int = 1800) async throws {
        
        // 1) Insert chunk records
        var records: [ChunkRecord] = []
        records.reserveCapacity(chunks.count)

        for c in chunks {
            let text = c.text.prefix(maxTextChars)
            let trimmed = String(text)
            let rec = ChunkRecord(docName: c.docName, pageNumber: c.pageNumber, chunkIndexOnPage: c.chunkIndexOnPage, text: trimmed)
            modelContext.insert(rec)
            records.append(rec)
        }

        try modelContext.save()

        // 2) Compute embeddings in batches and update records
        var i = 0
        while i < records.count {
            let end = min(i + batchSize, records.count)
            let batch = Array(records[i..<end])
            
            let inputs = batch.map(\.text)
            let vectors = try await client.embed(texts: inputs)
            
            for (rec, vec) in zip(batch, vectors) {
                rec.embeddings = floatsToData(vec)
                rec.embeddingDim = vec.count
            }
            
            try modelContext.save()
            i = end
        }
    }
}


fileprivate func floatsToData(_ floats: [Float]) -> Data {
    var copy = floats
    return Data(bytes: &copy, count: copy.count * MemoryLayout<Float>.size)
}

func dataToFloats(_ data: Data) -> [Float] {
    let count = data.count / MemoryLayout<Float>.size
    return data.withUnsafeBytes { rawPtr in
        let ptr = rawPtr.bindMemory(to: Float.self)
        return Array(ptr[0..<count])
    }
}
