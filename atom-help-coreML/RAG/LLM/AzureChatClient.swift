//
//  AzureChatClient.swift
//  atom-help-coreML
//
//  Created by Gowtham, Namuru on 08/01/26.
//

import Foundation

protocol ChatProvider {
    func chat(system: String, user: String) async throws -> String
}

struct AzureChatClient: ChatProvider {
    let endpoint: URL
    let deployment: String
    let apiKey: String
    let apiVersion: String
    
    struct Response: Decodable {
        struct Choice: Decodable {
            struct Message: Decodable {
                let role: String
                let content: String
            }

            let message: Message
        }

        let choices: [Choice]
    }

    func chat(system: String, user: String) async throws -> String {
        var url = endpoint
        url.append(path: "openai/deployments/\(deployment)/chat/completions")
        
        var comps = URLComponents(url: url, resolvingAgainstBaseURL: false)!
        comps.queryItems = [URLQueryItem(name: "api-version", value: apiVersion)]
        let finalURL = comps.url!
        
        var request = URLRequest(url: finalURL)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(apiKey, forHTTPHeaderField: "api-key")
        
        let body: [String: Any] = [
            "temperature": 0.2,
            "messages": [
                ["role": "system", "content": system],
                ["role": "user", "content": user]
            ]
        ]
        
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        
        let (data, response) = try await URLSession.shared.data(for: request)
        
        if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
            let msg = String(data: data, encoding: .utf8) ?? "Unknown error"
            throw NSError(domain: "AzureChatClient",
                          code: http.statusCode,
                          userInfo: [NSLocalizedDescriptionKey: msg])
        }
        
        let decoded = try JSONDecoder().decode(Response.self, from: data)
        return decoded.choices.first?.message.content ?? ""
    }
}
