//
//  QuestionVectorGeneration.swift
//  atom-help-coreML
//
//  Created by Gowtham, Namuru on 07/01/26.
//

import Foundation

class QuestionVectorGeneration {
    static func getVector(with client: EmbeddingsProvider, question: String) async throws -> [Float] {
        try await client.embed(text: question)
    }
}
