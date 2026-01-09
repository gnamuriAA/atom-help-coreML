//
//  ContentView.swift
//  atom-help-coreML
//
//  Created by Gowtham, Namuru on 07/01/26.
//

import SwiftUI
import SwiftData
import UniformTypeIdentifiers

struct ContentView: View {
    @ObservedObject var model: RAGViewModel
    @Environment(\.modelContext) private var modelContext
    @StateObject private var embedProgress = GlobalEmbeddingProgressViewModel()
    @State private var embeddedDoc: [String] = []
    @State private var selectedDoc: String? = nil
    
    @State private var showImporter = false
    @State private var importError: String?

    var body: some View {
        TabView {
            AtomChatView(model: model, embedProgress: embedProgress, selectedDoc: $selectedDoc, embeddedDoc: $embeddedDoc)
                .tabItem {
                    Label("Chat", systemImage: "message")
                }

            PDFListView()
                .tabItem {
                    Label("PDFs", systemImage: "doc.text")
                }
        }
        .onAppear {
            model.configureContext(modelContext: modelContext)
            Task {
                do {
                    try await model.generateChunksAndStoreEmbeddings { progress in
                        embedProgress.update(progress)
                    }
                } catch {
                    embedProgress.update(DetailedEmbeddingProgress(phase: .failed, completed: 0, total: 0, docName: error.localizedDescription, pageNumber: nil, chunkIndexOnPage: nil, batchStart: nil, batchEnd: nil, batchSize: nil))
                }
            }
        }
        .fileImporter(isPresented: $showImporter, allowedContentTypes: [UTType.pdf], allowsMultipleSelection: false) { result in
            handleImport(result)
        }
        .alert("Import Error", isPresented: Binding(get: { importError != nil}, set: { _ in importError = nil })) {
            Button("OK", role: .cancel) { }
        } message: {
            Text(importError ?? "")
        }
    }

    private func handleImport(_ result: Result<[URL], Error>) {
        do {
            let urls = try result.get()
            guard let url = urls.first else { return }
            
            let accessed = url.startAccessingSecurityScopedResource()
            defer { if accessed { url.stopAccessingSecurityScopedResource() } }
            
            let newDocName = url.deletingLastPathComponent().lastPathComponent
            
            Task { @MainActor in
                self.selectedDoc = newDocName
            }
        } catch {
            importError = "Failed to import PDF: \(error.localizedDescription)"
        }
    }
}

struct PDFPickerMenu: View {
    let embeddedDocs: [String]
    @Binding var selectedDoc: String?
    let onUploadTapped: () -> Void

    var body: some View {
        Menu {
            Button {
                selectedDoc = nil
            } label: {
                Label("All PDFs", systemImage: selectedDoc == nil ? "checkmark" : "")
            }

            if !embeddedDocs.isEmpty {
                Divider()
                
                ForEach(embeddedDocs, id: \.self) { doc in
                    Button {
                        selectedDoc = doc
                    } label: {
                        if selectedDoc == doc {
                            Label(doc, systemImage: "checkmark")
                        } else {
                            Text(doc)
                        }
                    }
                }
            }

            Divider()
            
            Button {
                onUploadTapped()
            } label: {
                Label("Upload New PDF", systemImage: "square.and.arrow.down")
            }
        } label: {
            HStack(spacing: 6) {
                Text(selectedDoc ?? "All PDFs")
                    .lineLimit(1)
                Image(systemName: "chevron.down")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            .font(.subheadline)
        }
    }
}


struct AtomChatView: View {

    @ObservedObject var model: RAGViewModel
    @ObservedObject var embedProgress: GlobalEmbeddingProgressViewModel
    @Binding var selectedDoc: String?
    @Binding var embeddedDoc: [String]
    @Environment(\.modelContext) private var modelContext
    @State private var showImporter = false
    @State private var importError: String?
    
    var body: some View {
        VStack {
            if let qaService = model.qaService {
                if embedProgress.isVisible, let progress = embedProgress.progress {
                    Group {
                        Spacer()
                        EmbeddingProgressBanner(progress: progress)
                            .transition(.move(edge: .top).combined(with: .opacity))
                        Spacer()
                    }
                } else {

                    header

                    NavigationStack {
                        ChatView(qaService: qaService, selectedDocumentNames: $selectedDoc)
                            .environmentObject(embedProgress)
                    }
                }
            } else {
                Text("Failed to load chat service")
            }

            if model.pages.isEmpty {
                Button {
                    Task {
                        try await model.generateChunksAndStoreEmbeddings { progress in
                            embedProgress.update(progress)
                        }
                    }
                } label: {
                    Text("Load Data!")
                }
            }
        }
        .onAppear {
            reloadDocs()
        }
    }

    private var header: some View {
        HStack {
            Text("Atom Help with CoreML")
                .font(.largeTitle)
            Spacer()
            
            PDFPickerMenu(embeddedDocs: embeddedDoc, selectedDoc: $selectedDoc) {
                showImporter = true
            }

            Button {
                reloadDocs()
            } label: {
                Image(systemName: "arrow.clockwise")
            }
            .buttonStyle(.plain)
        }
        .padding()
        .background(.thinMaterial)
    }

    func reloadDocs() {
        do {
            embeddedDoc = try fetchEmbeddedDocNames(modelContext: modelContext)

            if let selectedDoc, !embeddedDoc.contains(selectedDoc) {
                self.selectedDoc = nil
            }
        } catch {
            importError = "Failed to fetch embedded document names: \(error.localizedDescription)"
        }
    }

    @MainActor
    private func fetchEmbeddedDocNames(modelContext: ModelContext) throws -> [String] {
        let desc = FetchDescriptor<ChunkRecord>(
            predicate: #Predicate { $0.embeddings != nil }
        )

        let records = try modelContext.fetch(desc)
        let names = Set(records.compactMap { $0.docName })
        return names.sorted()
    }
}
