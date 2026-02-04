//
//  AzureOpenAIEmbeddingsClient.swift
//  atom-help-coreML
//
//  Created by Gowtham, Namuru on 07/01/26.
//

import Foundation

protocol EmbeddingsProvider {
    func embed(texts: [String], with dim: String) async throws -> [[Float]]
    func embed(text: String) async throws -> [Float]
}

struct AzureOpenAIEmbeddingsClient: EmbeddingsProvider {
    let endpoint: URL
    let deployment: String
    let apiKey: String
    let apiVersion: String

    struct EmbeddingResponse: Decodable {
        struct Item: Decodable {
            let embedding: [Float]
            let index: Int
        }

        let data: [Item]
    }

    func embed(texts: [String], with dim: String = "1536") async throws -> [[Float]] {
        var url = endpoint
        url.append(path: "openai/deployments/\(deployment)/embeddings")
        var comps = URLComponents(url: url, resolvingAgainstBaseURL: false)!
        comps.queryItems = [URLQueryItem(name: "api-version", value: apiVersion)]
        let finalURL = comps.url!
        
        var request = URLRequest(url: finalURL)
        request.httpMethod = "POST"
        request.addValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(apiKey, forHTTPHeaderField: "api-key")
        request.setValue(dim, forHTTPHeaderField: "dimensions")
        
        let body: [String: Any] = ["input": texts, "model": "text-embedding-3-small"]
        request.httpBody = try JSONSerialization.data(withJSONObject: body, options: [])
        
        let (data, response) = try await URLSession.shared.data(for: request)
        
        if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
            let msg = String(data: data, encoding: .utf8) ?? "Unknown error"
            throw NSError(domain: "AzureOpenAIEmbeddingsClient", code: http.statusCode, userInfo: [NSLocalizedDescriptionKey: msg])
        }
        
        let decoded = try JSONDecoder().decode(EmbeddingResponse.self, from: data)
        
        // Return embeddings ordered by index
        let sorted = decoded.data.sorted { $0.index < $1.index }
        return sorted.map{ $0.embedding }
    }

    func embed(text: String) async throws -> [Float] {
        let array = try await embed(texts: [text])
        return array[0]
    }
}
