//
//  ChunkRecord.swift
//  atom-help-coreML
//
//  Created by Gowtham, Namuru on 07/01/26.
//

import Foundation
import SwiftData

@Model
final class ChunkRecord {
    var docName: String
    var pageNumber: Int
    var chunkIndexOnPage: Int
    var text: String
    var dimension: String
    
    // Float32 bytes
    var embeddings: Data?
    var embeddingDim: Int?
    
    var createdAt: Date
    
    init(docName: String, pageNumber: Int, chunkIndexOnPage: Int, text: String, embeddings: Data? = nil, embeddingDim: Int? = nil, dimension: String, createdAt: Date = Date()) {
        self.docName = docName
        self.pageNumber = pageNumber
        self.chunkIndexOnPage = chunkIndexOnPage
        self.text = text
        self.embeddings = embeddings
        self.embeddingDim = embeddingDim
        self.createdAt = createdAt
        self.dimension = dimension
    }
}
