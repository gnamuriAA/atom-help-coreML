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
    @MainActor
    func index(chunks: [PDFChunk],
               batchSize: Int = 16,
               maxTextChars: Int = 1800,
               dim: String = "1536",
               onProgress: ((DetailedEmbeddingProgress) -> Void)? = nil) async throws {
        
        // 1) Insert chunk records
        var records: [ChunkRecord] = []
        records.reserveCapacity(chunks.count)

        for (idx, c) in chunks.enumerated() {
            let text = c.text.prefix(maxTextChars)
            let trimmed = String(text)
            let rec = ChunkRecord(docName: c.docName, pageNumber: c.pageNumber, chunkIndexOnPage: c.chunkIndexOnPage, text: trimmed, dimension: dim)
            modelContext.insert(rec)
            records.append(rec)
            
            // Update progress every ~10 inserts to avoid UI spam
            if idx % 10 == 0 || idx == chunks.count - 1 {
                onProgress?(
                    DetailedEmbeddingProgress(phase: .inserting,
                                              completed: idx + 1,
                                              total: chunks.count,
                                              docName: c.docName,
                                              pageNumber: c.pageNumber,
                                              chunkIndexOnPage: c.chunkIndexOnPage,
                                              batchStart: nil,
                                              batchEnd: nil,
                                              batchSize: nil)
                )
            }
        }

        onProgress?(
            DetailedEmbeddingProgress(phase: .saving,
                                      completed: records.count,
                                      total: chunks.count,
                                      docName: records.last?.docName,
                                      pageNumber: records.last.map { $0.pageNumber },
                                      chunkIndexOnPage: records.last.map { $0.chunkIndexOnPage },
                                      batchStart: nil,
                                      batchEnd: nil,
                                      batchSize: nil)
        )
        
        try modelContext.save()

        // 2) Compute embeddings in batches and update records
        var completed = 0
        var i = 0
        while i < records.count {
            let end = min(i + batchSize, records.count)
            let batch = Array(records[i..<end])
            let inputs = batch.map(\.text)
            
            let first = batch.first
            onProgress?(
                DetailedEmbeddingProgress(phase: .embedding, completed: completed, total: chunks.count, docName: first?.docName, pageNumber: first.map { $0.pageNumber }, chunkIndexOnPage: first.map { $0.chunkIndexOnPage }, batchStart: i, batchEnd: end, batchSize: batch.count)
            )
            
            let vectors: [[Float]] = try await Task.detached(priority: .userInitiated) {
                try await self.client.embed(texts: inputs, with: dim)
            }.value
            
            guard vectors.count == inputs.count else {
                throw NSError(domain: "ChunkEmbeddingIndexer", code: 1, userInfo: [NSLocalizedDescriptionKey: "Mismatch in embeddings count"])
            }
            guard vectors.allSatisfy({ !$0.isEmpty }) else {
                throw NSError(domain: "ChunkEmbeddingIndexer", code: 1, userInfo: [NSLocalizedDescriptionKey: "Empty embeddings"])
            }
            for idx in 0..<batch.count {
                let rec = batch[idx]
                let vec = vectors[idx]
                let data = floatsToData(vec)
                rec.embeddings = data
                rec.embeddingDim = vec.count
            }

            onProgress?(
                DetailedEmbeddingProgress(phase: .saving,
                                          completed: completed,
                                          total: chunks.count,
                                          docName: first?.docName,
                                          pageNumber: first.map { $0.pageNumber },
                                          chunkIndexOnPage: first.map { $0.chunkIndexOnPage },
                                          batchStart: i,
                                          batchEnd: end,
                                          batchSize: batch.count)
            )

            try modelContext.save()
            
            completed += batch.count
            onProgress?(
                DetailedEmbeddingProgress(phase: .saving,
                                          completed: completed,
                                          total: chunks.count,
                                          docName: batch.last?.docName,
                                          pageNumber: batch.last.map { $0.pageNumber },
                                          chunkIndexOnPage: batch.last.map { $0.chunkIndexOnPage },
                                          batchStart: i,
                                          batchEnd: end,
                                          batchSize: batch.count)
            )

            i = end
        }
        
        onProgress?(
            DetailedEmbeddingProgress(phase: .done,
                                      completed: chunks.count,
                                      total: chunks.count,
                                      docName: nil,
                                      pageNumber: nil,
                                      chunkIndexOnPage: nil,
                                      batchStart: nil,
                                      batchEnd: nil,
                                      batchSize: nil)
        )
    }
}


fileprivate func floatsToData(_ floats: [Float]) -> Data {
    floats.withUnsafeBufferPointer { buffer in
        Data(buffer: buffer)
    }
}

func dataToFloats(_ data: Data) -> [Float] {
    let count = data.count / MemoryLayout<Float>.size
    return data.withUnsafeBytes { rawPtr in
        let ptr = rawPtr.bindMemory(to: Float.self)
        return Array(ptr[0..<count])
    }
}
