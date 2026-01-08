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
                print("[DEBUG] Updated: doc=\(rec.docName) page=\(rec.pageNumber) chunk=\(rec.chunkIndexOnPage) bytes=\(data.count) dim=\(vec.count)")
            }
            try modelContext.save()
            
            do {
                let all = try modelContext.fetch(FetchDescriptor<ChunkRecord>())
                print("[DEBUG] Record count after embedding update: \(all.count)")
            } catch {
                print("[ERROR] Fetch after embedding update failed: \(error)")
            }
            if let first = batch.first {
                let docName = first.docName
                let pageNumber = first.pageNumber
                let chunkIndexOnPage = first.chunkIndexOnPage
                let p = #Predicate<ChunkRecord> {
                    $0.docName == docName &&
                    $0.pageNumber == pageNumber &&
                    $0.chunkIndexOnPage == chunkIndexOnPage
                }
                do {
                    let fetched = try modelContext.fetch(FetchDescriptor<ChunkRecord>(predicate: p)).first
                    print("Verify: embedding bytes = \(fetched?.embeddings?.count ?? 0), dim = \(fetched?.embeddingDim ?? -1)")
                } catch {
                    print("[ERROR] Fetch for verification failed: \(error)")
                }
            }
            i = end
        }
        try debugCounts(modelContext: modelContext)
    }

    @MainActor
    func debugCounts(modelContext: ModelContext) throws {
        let all = try modelContext.fetch(FetchDescriptor<ChunkRecord>())
        let withEmbedding = try modelContext.fetch(
            FetchDescriptor<ChunkRecord>(predicate: #Predicate { $0.embeddings != nil })
        )
        let withEmbeddingAndDim = try modelContext.fetch(
            FetchDescriptor<ChunkRecord>(predicate: #Predicate { $0.embeddings != nil && $0.embeddingDim != nil })
        )

        print("Total records: \(all.count)")
        print("Records with embedding: \(withEmbedding.count)")
        print("Records with embedding+dim: \(withEmbeddingAndDim.count)")

        if let sample = withEmbeddingAndDim.first {
            print("Sample doc=\(sample.docName) page=\(sample.pageNumber) dim=\(sample.embeddingDim ?? -1) embBytes=\(sample.embeddings?.count ?? 0)")
        }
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
