//
//  EmbeddingProgressViewModel.swift
//  atom-help-coreML
//
//  Created by Gowtham, Namuru on 09/01/26.
//

import Foundation

enum EmbeddingPhase: String, Sendable {
    case inserting = "Inserting"
    case embedding = "Embedding"
    case saving = "Saving"
    case done = "Done"
    case failed = "Failed"
}

struct DetailedEmbeddingProgress: Sendable {
    let phase: EmbeddingPhase
    let completed: Int
    let total: Int

    // Current chunk metadata
    let docName: String?
    let pageNumber: Int?
    let chunkIndexOnPage: Int?

    // Batch info
    let batchStart: Int?
    let batchEnd: Int?
    let batchSize: Int?
}

@MainActor
final class GlobalEmbeddingProgressViewModel: ObservableObject {
    @Published var progress: DetailedEmbeddingProgress? = nil
    @Published var isVisible: Bool = false
    
    func update(_ progress: DetailedEmbeddingProgress) {
        self.progress = progress
        isVisible = (progress.phase != .done)
        print("Progress for phase \(progress.phase.rawValue) and isVisible \(isVisible)")
        
        if progress.phase == .done {
            // Hide after a short moment so user sees "Done"
            
            Task { @MainActor in
                try? await Task.sleep(nanoseconds: 900_000_000)
                self.isVisible = false
                self.progress = nil
            }
        }
    }

    func hideNow() {
        isVisible = false
        progress = nil
    }
}
