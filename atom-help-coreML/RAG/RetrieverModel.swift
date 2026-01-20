//
//  RetrieverModel.swift
//  atom-help-coreML
//
//  Created by Gowtham, Namuru on 07/01/26.
//

import Accelerate
import Foundation
import SwiftData

struct RetrievedChunk: Identifiable {
    let id = UUID()
    let record: ChunkRecord
    let score: Float
}

class RetrieverModel {
    private var modelContext: ModelContext
    
    init(modelContext: ModelContext) {
        self.modelContext = modelContext
    }
    
    func cosineSimilarityAccelerate(_ a: [Float], _ b: [Float]) -> Float {
        guard a.count == b.count, !a.isEmpty else {
            return -1
        }

        var dot: Float = 0
        vDSP_dotpr(a, 1, b, 1, &dot, vDSP_Length(a.count))
        
        var a2: Float = 0
        vDSP_dotpr(a, 1, a, 1, &a2, vDSP_Length(a.count))

        var b2: Float = 0
        vDSP_dotpr(b, 1, b, 1, &b2, vDSP_Length(b.count))

        let denom = sqrt(a2) * sqrt(b2)
        return denom == 0 ? -1 : dot / denom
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
    }

    @MainActor func topK(for questionEmbedding: [Float], selectedDoc: String? = nil, k: Int = 6, dimension: String) throws -> [RetrievedChunk] {
        let predicate: Predicate<ChunkRecord>?
        if let selectedDoc {
            predicate = #Predicate { $0.embeddings != nil && $0.embeddingDim != nil && $0.docName == selectedDoc && dimension == $0.dimension }
        } else {
            predicate = #Predicate { $0.embeddings != nil && $0.embeddingDim != nil && dimension == $0.dimension }
        }
        
        let desc = FetchDescriptor<ChunkRecord>(predicate: predicate)

        let all = try modelContext.fetch(desc)
        guard !all.isEmpty else { return [] }
        
        var scored: [RetrievedChunk] = []
        scored.reserveCapacity(all.count)

        for r in all {
            guard let data = r.embeddings,
                  let dim = r.embeddingDim,
                  dim == questionEmbedding.count else { continue }
            
            let vec = dataToFloats(data)
            let score = cosineSimilarityAccelerate(questionEmbedding, vec)
            scored.append(RetrievedChunk(record: r, score: score))
        }
        
        scored.sort { $0.score > $1.score }
        return Array(scored.prefix(k))
    }
}
