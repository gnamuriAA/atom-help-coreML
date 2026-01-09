//
//  PDFListView.swift
//  atom-help-coreML
//
//  Created by Gowtham, Namuru on 09/01/26.
//

import SwiftUI
import PDFKit

struct PDFPageImageViewItem: Identifiable, Hashable {
    let id = UUID()
    let pdfName: String
    let pdfURL: URL
    let pageNumber: Int
    let pageCount: Int
}

struct PDFListView: View {
    @State private var pdfs: [BundledPDF] = LoadPDFs.loadAllPDFs()
    @State private var selectedPDF: BundledPDF? = nil
    @State private var selectedItem: PDFPageImageViewItem? = nil
    
    @State private var items: [PDFPageImageViewItem] = []
    private let columns = [GridItem(.adaptive(minimum: 140), spacing: 12)]

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                header
                ScrollView {
                    LazyVGrid(columns: columns, spacing: 12) {
                        ForEach(items) { item in
                            Button {
                                selectedItem = item
                            } label: {
                                PDFPageThumbCellBundle(item: item)
                            }
                        }
                    }
                    .padding()
                }
            }
            .navigationTitle("Images")
            .navigationBarTitleDisplayMode(.inline)
            .onAppear {
                buildItems()
            }
            .navigationDestination(item: $selectedItem) { item in
                PDFViewerScreen(pdfURL: item.pdfURL, title: item.pdfName, initialPage: item.pageNumber)
            }
        }
    }

    private var header: some View {
        HStack(spacing: 12) {
            Menu {
                Button {
                    selectedPDF = nil
                    buildItems()
                } label: {
                    Label("All PDFs", systemImage: selectedPDF == nil ? "checkmark" : "")
                }

                Divider()

                ForEach(pdfs) { pdf in
                    Button {
                        selectedPDF = pdf
                        buildItems()
                    } label: {
                        if selectedPDF == pdf {
                            Label(pdf.name, systemImage: "checkmark")
                        } else {
                            Text(pdf.name)
                        }
                    }
                }
            } label: {
                HStack(spacing: 6) {
                    Text(selectedPDF?.name ?? "All PDFs")
                        .lineLimit(1)
                    
                    Image(systemName: "chevron.down")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                .font(.subheadline)
            }
            
            Spacer()
            
            Text("\(items.count) Pages")
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
        .padding(.horizontal)
        .padding(.vertical, 10)
        .background(.thinMaterial)
    }
    
    
    private func buildItems() {
        let list = (selectedPDF == nil) ? pdfs : [selectedPDF!]
        
        var newItems: [PDFPageImageViewItem] = []
        
        
        for pdf in list {
            guard let pdfDocument = PDFDocument(url: pdf.url) else {
                continue
            }
            newItems.append(
                PDFPageImageViewItem(pdfName: pdf.name, pdfURL: pdf.url, pageNumber: 1, pageCount: pdfDocument.pageCount)
            )
        }
        items = newItems
    }
}


enum LoadPDFs {
    static func loadAllPDFs() -> [BundledPDF] {
        guard let pdfURLs = Bundle.main.urls(forResourcesWithExtension: "pdf", subdirectory: nil) else {
            return []
        }
        
        return pdfURLs
            .map { url in
                BundledPDF(name: url.deletingPathExtension().lastPathComponent, url: url)
            }
            .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }
}

struct BundledPDF: Identifiable, Hashable {
    let id = UUID()
    let name: String
    let url: URL
}



struct PDFPageThumbCellBundle: View {
    let item: PDFPageImageViewItem
    @State var image: UIImage?

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            ZStack {
                RoundedRectangle(cornerRadius: 14)
                    .fill(Color(.secondarySystemBackground))
                
                if let image {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFit()
                        .clipShape(RoundedRectangle(cornerRadius: 14))
                } else {
                    ProgressView()
                }
            }
            .frame(height: 190)
            
            Text(item.pdfName)
                .font(.caption)
                .lineLimit(1)

            Text("Pages \(item.pageCount)")
                .font(.caption2)
                .foregroundStyle(.secondary)
                
        }
        .task {
            await load()
        }
    }

    private func cacheKey() -> String {
        "\(item.pdfURL.lastPathComponent)#thumb"
    }
    
    private func load() async {
        let key = cacheKey()
        if let cached = ImageCache.shared.get(key) {
            self.image = cached
            return
        }
        
        let rendered = await Task.detached(priority: .userInitiated) {
            PDFThumbnailRenderer.renderPage(pdfURL: item.pdfURL, pageNumber: item.pageNumber, maxWidth: 700)
        }.value
        
        if let rendered {
            ImageCache.shared.set(rendered, for: key)
            self.image = rendered
        }
    }
}


final class ImageCache {
    static let shared = ImageCache()
    private let cache = NSCache<NSString, UIImage>()
    func get(_ key: String) -> UIImage? { cache.object(forKey: key as NSString) }
    func set(_ image: UIImage, for key: String) { cache.setObject(image, forKey: key as NSString) }
}

enum PDFThumbnailRenderer {
    static func renderPage(pdfURL: URL, pageNumber: Int, maxWidth: CGFloat = 700) -> UIImage? {
        guard let doc = PDFDocument(url: pdfURL),
              pageNumber >= 1,
              pageNumber <= doc.pageCount,
              let page = doc.page(at: pageNumber - 1)
        else { return nil }

        let bounds = page.bounds(for: .mediaBox)
        let scale = maxWidth / bounds.width
        let size = CGSize(width: bounds.width * scale, height: bounds.height * scale)

        let renderer = UIGraphicsImageRenderer(size: size)
        return renderer.image { ctx in
            UIColor.white.setFill()
            ctx.fill(CGRect(origin: .zero, size: size))
            ctx.cgContext.saveGState()
            ctx.cgContext.scaleBy(x: scale, y: scale)
            page.draw(with: .mediaBox, to: ctx.cgContext)
            ctx.cgContext.restoreGState()
        }
    }
}
