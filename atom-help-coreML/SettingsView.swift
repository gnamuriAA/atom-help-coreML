//
//  SettingsView.swift
//  atom-help-coreML
//
//  Created by Gowtham, Namuru on 04/02/26.
//

import SwiftUI


enum Choice: String, CaseIterable, Identifiable {
    case localEmbeddingAndLLM = "Apple Intelligence & NLEmbedding"
    case azure = "Azure Embedding & LLM"
    var id: Self { self }
}

struct SettingsView: View {
    @Binding var choice: Choice
    
    var body: some View {
        VStack(spacing: 16) {
            Text("Selected: \(choice.rawValue)")
                .font(.headline)
            
            Picker("Choose one", selection: $choice) {
                ForEach(Choice.allCases) { c in
                    Text(c.rawValue).tag(c)
                }
            }
            .pickerStyle(.segmented)
        }
        .padding()
    }
}
