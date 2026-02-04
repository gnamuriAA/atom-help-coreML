//
//  PDFTableDetector.swift
//  atom-help-coreML
//
//  Created by Gowtham, Namuru on 23/01/26.
//

import Foundation
import PDFKit
import CoreGraphics

// MARK: - Models

public struct DetectedTable {
    public let pageIndex: Int
    public let boundingBox: CGRect
    public let rows: [[String]]          // plain text per cell
    public let columnXCenters: [CGFloat] // for debugging/inspection
    public let confidence: CGFloat
}

fileprivate struct WordBox {
    let text: String
    let rect: CGRect
    var xCenter: CGFloat { rect.midX }
    var yCenter: CGFloat { rect.midY }
}

fileprivate struct LineBox {
    let rect: CGRect
    let words: [WordBox]
    var yTop: CGFloat { rect.minY }
    var yBottom: CGFloat { rect.maxY }
    var yCenter: CGFloat { rect.midY }
}

// MARK: - Table Detector

public final class PDFTableDetector {

    // Tunables you can tweak for your corpus
    public struct Params {
        public var pageTopBottomMarginIgnore: CGFloat = 12      // ignore near page edges
        public var lineMergeTolerance: CGFloat = 3              // merge line fragments within this vertical delta (pt)
        public var wordGapMin: CGFloat = 1.5                    // if gap between characters > this, start a new word
        public var columnXTolerance: CGFloat = 8                // cluster x-centers within this range
        public var minRows: Int = 3                             // tables must have >= 3 rows
        public var minCols: Int = 2                             // and >= 2 columns
        public var minColumnSupportLines: Int = 3               // a column must appear in >= 3 lines
        public var interRowGapTolerance: CGFloat = 9            // rows should be spaced within this variance
        public var colSnapUsingWeightedMedian: Bool = true      // robust column centroiding
        public init() {}
    }

    private let params: Params

    public init(params: Params = Params()) {
        self.params = params
    }

    // Public entry: detect tables on a PDFPage.
    public func detectTables(on page: PDFPage) -> [DetectedTable] {
        guard let doc = page.document else { return [] } // page.document is provided by PDFKit. [8](https://developer.apple.com/documentation/pdfkit/pdfpage/document)
        let pageIndex = doc.index(for: page)
        let pageBounds = page.bounds(for: .mediaBox)     // page bounds in page space. [1](https://developer.apple.com/documentation/pdfkit/pdfpage)

        // 1) Extract lines (text + geometry) from PDFKit selections.
        let lineBoxes = extractLinesAndWords(page: page, pageBounds: pageBounds)

        if lineBoxes.isEmpty { return [] }

        // 2) Build global column hypotheses from word x-centers.
        let colCenters = inferColumnCenters(from: lineBoxes)

        // 3) Sweep lines to locate consecutive regions that satisfy a “table” definition.
        let tables = sliceIntoTables(lines: lineBoxes, colCenters: colCenters, pageIndex: pageIndex)

        return tables
    }

    // MARK: - Step 1: Extract lines & words with geometry

    private func extractLinesAndWords(page: PDFPage, pageBounds: CGRect) -> [LineBox] {
        let nChars = page.numberOfCharacters // number of characters on page. [2](https://developer.apple.com/documentation/pdfkit/pdfpage/numberofcharacters)
        guard nChars > 0 else { return [] }

        // Build a page-wide selection, then split by lines. [3](https://docs.developer.apple.com/documentation/pdfkit/read-operations)[4](https://developer.apple.com/documentation/pdfkit/pdfselection)
        guard let doc = page.document,
              let pageSel = doc.selection(from: page, atCharacterIndex: 0, to: page, atCharacterIndex: max(nChars-1, 0))
        else { return [] }

        let lineSelections = pageSel.selectionsByLine() // one selection per visual line (may have multiple text ranges). [4](https://developer.apple.com/documentation/pdfkit/pdfselection)

        // Use the page’s full text to index characters by NSRange.
        let pageText = page.string ?? "" // textual content for the page. [1](https://developer.apple.com/documentation/pdfkit/pdfpage)
        let scalars = Array(pageText)    // indexing convenience

        var lineBoxes: [LineBox] = []

        for lineSel in lineSelections {
            let lineRect = lineSel.bounds(for: page) // selection rect in page space. [4](https://developer.apple.com/documentation/pdfkit/pdfselection)
            // Guard out very top/bottom noise
            if lineRect.minY < pageBounds.minY + params.pageTopBottomMarginIgnore ||
               lineRect.maxY > pageBounds.maxY - params.pageTopBottomMarginIgnore {
                // still include; margin mostly for later
            }

            // Pull all text ranges that compose this line selection. [4](https://developer.apple.com/documentation/pdfkit/pdfselection)
            let rangeCount = lineSel.numberOfTextRanges(on: page)
            var mergedRanges: [NSRange] = []
            for i in 0..<rangeCount {
                let r = lineSel.range(at: i, on: page)
                mergedRanges.append(r)
            }
            // Merge contiguous/near-contiguous ranges within the same line
            mergedRanges = mergeRanges(mergedRanges)

            // Build words for this line by walking characters inside merged ranges.
            var words: [WordBox] = []
            for r in mergedRanges {
                // defensive bounds
                guard r.location >= 0, r.length > 0, r.location + r.length <= scalars.count else { continue }
                // Walk chars and split by whitespace into word runs
                var runStart: Int? = nil
                for i in r.location ..< (r.location + r.length) {
                    let ch = scalars[i]
                    if ch.isWhitespace {
                        if let s = runStart {
                            let wordRange = NSRange(location: s, length: i - s)
                            if let w = wordFromRange(wordRange, on: page, scalars: scalars) {
                                words.append(w)
                            }
                            runStart = nil
                        }
                    } else {
                        if runStart == nil { runStart = i }
                    }
                }
                if let s = runStart {
                    let wordRange = NSRange(location: s, length: r.location + r.length - s)
                    if let w = wordFromRange(wordRange, on: page, scalars: scalars) {
                        words.append(w)
                    }
                }
            }

            // Sort words left-to-right
            let sortedWords = words.sorted { $0.rect.minX < $1.rect.minX }
            if !sortedWords.isEmpty {
                lineBoxes.append(LineBox(rect: lineRect, words: sortedWords))
            }
        }

        // Sort lines top-to-bottom (PDF space origin is lower-left).
        return lineBoxes.sorted { $0.rect.minY < $1.rect.minY }
    }

    private func wordFromRange(_ r: NSRange, on page: PDFPage, scalars: [Character]) -> WordBox? {
        // Use PDFKit selection(for: NSRange) for geometry; this is generally reliable. [5](https://developer.apple.com/documentation/pdfkit/pdfpage/selection%28for:%29-20y9d)
        guard let sel = page.selection(for: r) else { return nil }
        let rect = sel.bounds(for: page) // selection bounds in page space. [4](https://developer.apple.com/documentation/pdfkit/pdfselection)

        // Extract text for range from our cached page string
        let start = r.location
        let end = r.location + r.length
        guard start >= 0, end <= scalars.count else { return nil }
        let txt = String(scalars[start..<end]).trimmingCharacters(in: .whitespacesAndNewlines)
        guard !txt.isEmpty else { return nil }

        return WordBox(text: txt, rect: rect)
    }

    private func mergeRanges(_ ranges: [NSRange]) -> [NSRange] {
        if ranges.isEmpty { return [] }
        let sorted = ranges.sorted { $0.location < $1.location }
        var result: [NSRange] = [sorted[0]]
        for r in sorted.dropFirst() {
            var last = result.removeLast()
            let lastEnd = last.location + last.length
            if r.location <= lastEnd + 1 {
                // merge
                let newEnd = max(lastEnd, r.location + r.length)
                last.length = newEnd - last.location
                result.append(last)
            } else {
                result.append(last)
                result.append(r)
            }
        }
        return result
    }

    // MARK: - Step 2: Infer column centers by clustering word x-centers

    private func inferColumnCenters(from lines: [LineBox]) -> [CGFloat] {
        // Collect all candidate x centers from lines that have multiple words.
        var centers: [CGFloat] = []
        for line in lines {
            guard line.words.count >= 2 else { continue }
            centers.append(contentsOf: line.words.map { $0.xCenter })
        }

        guard !centers.isEmpty else { return [] }
        centers.sort()

        // Greedy 1-D clustering with tolerance
        var clusters: [[CGFloat]] = []
        var current: [CGFloat] = [centers[0]]
        for x in centers.dropFirst() {
            if abs(x - current.last!) <= params.columnXTolerance {
                current.append(x)
            } else {
                clusters.append(current)
                current = [x]
            }
        }
        clusters.append(current)

        // Compute robust center for clusters with enough support
        var colCenters: [CGFloat] = []
        for group in clusters {
            if group.count >= params.minColumnSupportLines {
                if params.colSnapUsingWeightedMedian {
                    colCenters.append(weightedMedian(group))
                } else {
                    colCenters.append(group.reduce(0, +) / CGFloat(group.count))
                }
            }
        }
        return colCenters.sorted()
    }

    private func weightedMedian(_ xs: [CGFloat]) -> CGFloat {
        let ys = xs.sorted()
        return ys[ys.count/2]
    }

    // MARK: - Step 3: Slice consecutive lines into tables

    private func sliceIntoTables(lines: [LineBox], colCenters: [CGFloat], pageIndex: Int) -> [DetectedTable] {
        guard colCenters.count >= params.minCols else { return [] }

        var tables: [DetectedTable] = []
        var window: [LineBox] = []

        func flushWindowIfTable() {
            guard window.count >= params.minRows else { window.removeAll(); return }
            if let table = buildTable(from: window, colCenters: colCenters, pageIndex: pageIndex) {
                tables.append(table)
            }
            window.removeAll()
        }

        var prevYCenter: CGFloat?
        for line in lines {
            if line.words.count < params.minCols {
                flushWindowIfTable()
                continue
            }
            // Check vertical spacing consistency
            if let p = prevYCenter {
                let gap = line.yCenter - p
                if !window.isEmpty && abs(gap - (window.last!.yCenter - (window.count >= 2 ? window[window.count-2].yCenter : window.last!.yCenter))) > params.interRowGapTolerance {
                    flushWindowIfTable()
                }
            }
            window.append(line)
            prevYCenter = line.yCenter
        }
        flushWindowIfTable()
        return tables
    }

    private func buildTable(from lines: [LineBox], colCenters: [CGFloat], pageIndex: Int) -> DetectedTable? {
        // Assign each word to nearest column by x-center; aggregate per row.
        let colCount = colCenters.count
        var rows: [[String]] = []

        for line in lines {
            var cells: [[String]] = Array(repeating: [], count: colCount)
            for w in line.words {
                // find nearest column
                var bestIdx = 0
                var bestDist = CGFloat.greatestFiniteMagnitude
                for (i, cx) in colCenters.enumerated() {
                    let d = abs(w.xCenter - cx)
                    if d < bestDist { bestDist = d; bestIdx = i }
                }
                cells[bestIdx].append(w.text)
            }
            rows.append(cells.map { $0.joined(separator: " ") })
        }

        // Compute bbox union
        let bbox = lines.reduce(CGRect.null) { partial, line in
            partial.union(line.rect)
        }

        // Simple confidence: based on fraction of non-empty cells and column stability
        let nonEmpty = rows.flatMap { $0 }.filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }.count
        let confidence = CGFloat(nonEmpty) / CGFloat(rows.count * colCount)

        guard rows.count >= params.minRows, colCount >= params.minCols else { return nil }
        return DetectedTable(pageIndex: pageIndex, boundingBox: bbox, rows: rows, columnXCenters: colCenters, confidence: confidence)
    }
}

// MARK: - Helpers

fileprivate extension Character {
    var isWhitespace: Bool { self.unicodeScalars.allSatisfy { CharacterSet.whitespacesAndNewlines.contains($0) } }
}

