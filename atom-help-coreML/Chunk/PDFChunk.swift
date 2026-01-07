//
//  PDFChunk.swift
//  atom-help-coreML
//
//  Created by Gowtham, Namuru on 07/01/26.
//

import Foundation
import NaturalLanguage

struct PDFChunk {
    let docName: String
    let pageNumber: Int
    let chunkIndexOnPage: Int
    let text: String
}

class ChunkGenerator {
    // MARK: - Page → Chunk conversion
    func chunkPages(docName: String,
                    pages: [PDFPageText],
                    maxChars: Int = 900,
                    overlapChars: Int = 150) -> [PDFChunk] {

        var out: [PDFChunk] = []
        out.reserveCapacity(pages.count * 2)

        for page in pages {
            let chunkTexts = makeChunks(from: page.text, maxChars: maxChars, overlapChars: overlapChars)
            for (idx, chunkText) in chunkTexts.enumerated() {
                out.append(PDFChunk(
                    docName: docName,
                    pageNumber: page.pageNumber,
                    chunkIndexOnPage: idx,
                    text: chunkText
                ))
            }
        }
        return out
    }
}
// MARK: - Normalization
private extension ChunkGenerator {
    func normalizeText(_ text: String) -> String {
        let replaced = text
            .replacingOccurrences(of: "\r", with: "\n")
            .replacingOccurrences(of: "\t", with: " ")
        
        // Clean each line (collapse multiple spaces)
        let lines = replaced
            .split(separator: "\n", omittingEmptySubsequences: false)
            .map { line -> String in
                line
                    .replacingOccurrences(of: #" {2,}"#, with: " ", options: .regularExpression)
                    .trimmingCharacters(in: .whitespaces)
            }
        
        // Collapse excessive blank lines
        return lines
            .joined(separator: "\n")
            .replacingOccurrences(of: #"\n{3,}"#, with: "\n\n", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
    // MARK: - Sentence splitting (iOS-native)
private extension ChunkGenerator {
    func splitIntoSentences(_ text: String) -> [String] {
        let clean = text.replacingOccurrences(of: "\n", with: " ").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty else { return [] }
        
        let tokenizer = NLTokenizer(unit: .sentence)
        tokenizer.string = clean
        
        var out: [String] = []
        out.reserveCapacity(32)
        
        tokenizer.enumerateTokens(in: clean.startIndex..<clean.endIndex) { range, _ in
            let s = clean[range].trimmingCharacters(in: .whitespacesAndNewlines)
            if !s.isEmpty { out.append(String(s)) }
            return true
        }
        
        return out.isEmpty ? [clean] : out
    }
}
    // MARK: - Hard split fallback (rare)
private extension ChunkGenerator {
    func hardSplit(_ text: String, maxChars: Int, overlapChars: Int) -> [String] {
        let clean = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard clean.count > maxChars else { return [clean] }
        
        var out: [String] = []
        out.reserveCapacity((clean.count / maxChars) + 2)
        
        var start = clean.startIndex
        
        while start < clean.endIndex {
            let end = clean.index(start, offsetBy: maxChars, limitedBy: clean.endIndex) ?? clean.endIndex
            let piece = String(clean[start..<end]).trimmingCharacters(in: .whitespacesAndNewlines)
            if !piece.isEmpty { out.append(piece) }
            
            if end == clean.endIndex { break }
            
            // Overlap
            if overlapChars > 0 {
                start = clean.index(end, offsetBy: -overlapChars, limitedBy: clean.startIndex) ?? clean.startIndex
            } else {
                start = end
            }
        }
        
        return out
    }
}

    // MARK: - Chunking core
private extension ChunkGenerator {
    /// Produces chunks up to `maxChars`, preferring paragraph boundaries.
    /// If a paragraph exceeds `maxChars`, it falls back to sentence splitting.
    /// Adds `overlapChars` overlap between consecutive chunks.
    func makeChunks(from text: String, maxChars: Int = 900, overlapChars: Int = 150) -> [String] {
        let clean = normalizeText(text)
        guard !clean.isEmpty else { return [] }
        if clean.count <= maxChars { return [clean] }

        // Split into paragraphs first
        let paragraphs = clean
            .components(separatedBy: "\n\n")
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }

        var chunks: [String] = []
        chunks.reserveCapacity(max(2, paragraphs.count / 2))

        var current = ""

        func flush() {
            let trimmed = current.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty { chunks.append(trimmed) }
            current = ""
        }

        func canAppend(_ addition: String) -> Bool {
            if current.isEmpty { return addition.count <= maxChars }
            return (current.count + 2 + addition.count) <= maxChars // +2 for "\n\n"
        }

        func append(_ addition: String) {
            if current.isEmpty { current = addition }
            else { current += "\n\n" + addition }
        }

        for para in paragraphs {
            if para.count <= maxChars {
                if canAppend(para) { append(para) }
                else { flush(); current = para }
                continue
            }

            // Paragraph too large → sentence split
            let sentences = splitIntoSentences(para)
            for s in sentences {
                if s.count > maxChars {
                    // Extremely long sentence → hard split
                    let hard = hardSplit(s, maxChars: maxChars, overlapChars: overlapChars)
                    if !current.isEmpty { flush() }
                    chunks.append(contentsOf: hard)
                    continue
                }

                if canAppend(s) { append(s) }
                else { flush(); current = s }
            }
        }

        flush()

        // Add overlap between chunks (character-based)
        guard overlapChars > 0, chunks.count > 1 else { return chunks }

        var overlapped: [String] = []
        overlapped.reserveCapacity(chunks.count)

        for i in 0..<chunks.count {
            if i == 0 {
                overlapped.append(chunks[i])
            } else {
                let prev = chunks[i - 1]
                let overlap = String(prev.suffix(overlapChars))
                let merged = (overlap + "\n" + chunks[i]).trimmingCharacters(in: .whitespacesAndNewlines)
                overlapped.append(merged)
            }
        }
        return overlapped
    }
}
