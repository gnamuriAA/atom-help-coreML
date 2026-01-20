//
//  ChatView.swift
//  atom-help-coreML
//
//  Created by Gowtham, Namuru on 08/01/26.
//

import SwiftUI

struct ChatView: View {
    @State private var input: String = ""
    @State private var messages: [ChatMessage] = [
        .init(role: .assistant, text: "Ask me anything about the uploaded documents!")
    ]

    let qaService: QAService
    @Binding var selectedDocumentNames: String?
    @Binding var selectedDimension: String?
    
    var body: some View {
        VStack(spacing: .zero) {
            chatList
            
            Divider()
            
            composer
        }
    }

    private var chatList: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: 4) {
                    ForEach(messages) { message in
                        ChatBubble(message: message)
                            .id(message.id)
                    }
                }
                .padding(.vertical, 8)
            }
            .onChange(of: messages.count) { oldValue, newValue in
                scrollToBottom(proxy)
            }
        }
        .background(Color(.systemGroupedBackground))
    }

    private var composer: some View {
        HStack(spacing: 10) {
            TextField("Ask from PDFs...", text: $input, axis: .vertical)
                .textFieldStyle(.roundedBorder)
                .lineLimit(1...4)
            
            Button {
                send()
            } label: {
                Image(systemName: "paperplane.fill")
                    .font(.system(size: 28))
            }
            .disabled(input.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        }
        .padding()
        .background(Color(.systemBackground))
    }
    
    private func scrollToBottom(_ proxy: ScrollViewProxy) {
        DispatchQueue.main.async {
            if let last = messages.last {
                proxy.scrollTo(last.id, anchor: .bottom)
            }
        }
    }

    private func send() {
        let question = input.trimmingCharacters(in: .whitespacesAndNewlines)
        
        guard !question.isEmpty else { return }
        
        input = ""
        
        messages.append(.init(role: .user, text: question))
        
        Task {
            let response = await qaService.answer(question, from: selectedDocumentNames, with: selectedDimension ?? "1536")
            await MainActor.run {
                messages.append(.init(role: .assistant, text: response))
            }
        }
    }
}
