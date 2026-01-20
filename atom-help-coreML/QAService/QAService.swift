//
//  QAService.swift
//  atom-help-coreML
//
//  Created by Gowtham, Namuru on 08/01/26.
//

import SwiftData

final class QAService {
    private let embeddingsClient: AzureOpenAIEmbeddingsClient
    private let chatClient: AzureChatClient
    private let retriever: RetrieverModel

    init(modelContext: ModelContext, embeddingsClient: AzureOpenAIEmbeddingsClient, chatClient: AzureChatClient) {
        self.embeddingsClient = embeddingsClient
        self.chatClient = chatClient
        self.retriever = RetrieverModel(modelContext: modelContext)
    }

    func answer(_ question: String, from pdfName: String?, with dimension: String) async -> String {
        do {
            // 1.Embed Question
            let qVec = try await QuestionVectorGeneration.getVector(with: embeddingsClient, question: question)
            
            // 2. Retrieve Chunks
            let top = try await retriever.topK(for: qVec, selectedDoc: pdfName, dimension: dimension)
            if top.isEmpty {
                return "Not found in the provided PDFs."
            }
            
            // 3. Build Prompt
            let system = PromptBuilder.systemPrompt()
            let user = PromptBuilder.userPrompt(question: question, chunks: top)
            
            // 4. LLM Answer
            let answer = try await chatClient.chat(system: system, user: user)
            return answer.trimmingCharacters(in: .whitespacesAndNewlines)
        } catch {
            return "Error: \(error.localizedDescription)"
        }
    }
}
