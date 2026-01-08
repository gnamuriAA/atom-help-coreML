//
//  ChatModel.swift
//  atom-help-coreML
//
//  Created by Gowtham, Namuru on 08/01/26.
//

import Foundation

enum ChatRole: String, CaseIterable {
    case user, assistant, system
}

struct ChatMessage: Identifiable, Hashable {
    let id = UUID()
    let role: ChatRole
    let text: String
    let date: Date = Date()
}
