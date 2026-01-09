//
//  PDFRender.swift
//  atom-help-coreML
//
//  Created by Gowtham, Namuru on 09/01/26.
//

import PDFKit
import UIKit

struct RenderedPDFPage {
    let image: UIImage
    let pageBounds: CGRect
    let scale: CGFloat
    let page: PDFPage
}

enum PDFRender {
    static func render(docURL: URL, pageNumber: Int, maxWidth: CGFloat = 1400) -> RenderedPDFPage? {
        guard let doc = PDFDocument(url: docURL), pageNumber >= 1, pageNumber <= doc.pageCount, let page = doc.page(at: pageNumber - 1) else {
            return nil
        }

        let bounds = page.bounds(for: .mediaBox)
        let scale = maxWidth / bounds.width
        let size = CGSize(width: bounds.width * scale, height: bounds.height * scale)
        
        let renderer = UIGraphicsImageRenderer(size: size)
        let img = renderer.image { ctx in
            UIColor.white.setFill()
            ctx.fill(CGRect(origin: .zero, size: size))
            ctx.cgContext.saveGState()
            ctx.cgContext.scaleBy(x: scale, y: scale)
            page.draw(with: .mediaBox, to: ctx.cgContext)
            ctx.cgContext.resetClip()
        }
        
        return RenderedPDFPage(image: img, pageBounds: bounds, scale: scale, page: page)
    }
}

enum PDFTextBoundsFinder {
    static func bounds(for chunkText: String, on page: PDFPage) -> CGRect? {
        guard let pageText = page.string else { return nil }
        let trimmed = chunkText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        
        let needle: String = String(trimmed.prefix(160))
        
        guard let swiftRange = pageText.range(of: needle, options: [.caseInsensitive]) else {
            return nil
        }
        
        let nsRange = NSRange(swiftRange, in: pageText)
        
        
        guard let selection = page.selection(for: nsRange) else {
            return nil
        }

        return nil
        
    }
}


enum PDFCropper {
    static func pdfRectToImageRect(_ pdfRect: CGRect, rendered: RenderedPDFPage) -> CGRect {
        let pageBounds = rendered.pageBounds
        let s = rendered.scale
        
        let x = (pdfRect.minX - pageBounds.minY) * s
        let yFromBottom = (pdfRect.minY - pageBounds.minY) * s
        let w = pdfRect.width * s
        let h = pdfRect.height * s
        
        // Flip Y (PDF origin bottom-left, image origin top-left)
        let imageH = rendered.image.size.height
        let y = imageH - yFromBottom - h
        
        return CGRect(x: x, y: y, width: w, height: h)
    }

    static func insectClamp(_ rect: CGRect, imageSize: CGSize, pad: CGFloat) -> CGRect {
        var r = rect.insetBy(dx: -pad, dy: -pad)
        r = r.intersection(CGRect(origin: .zero, size: imageSize))
        return r.isNull ? CGRect(origin: .zero, size: imageSize) : r
    }

    static func crop(_ image: UIImage, to rect: CGRect) -> UIImage? {
        guard let cg = image.cgImage else { return nil }
        let rr = rect.integral
        guard let cropped = cg.cropping(to: rr) else { return nil }
        return UIImage(cgImage: cropped, scale: image.scale, orientation: image.imageOrientation)
    }
}


enum PDFSnippetGenerator {
    static func snippet(docURL: URL, pageNumber: Int, chunkText: String) async -> UIImage? {
        guard let rendered = PDFRender.render(docURL: docURL, pageNumber: pageNumber, maxWidth: 1400) else {
            return nil
        }
        
        if let pdfRect = PDFTextBoundsFinder.bounds(for: chunkText, on: rendered.page) {
            let imageRect = PDFCropper.pdfRectToImageRect(pdfRect, rendered: rendered)
            let padding = PDFCropper.insectClamp(imageRect, imageSize: rendered.image.size, pad: 28)
            
            if let cropped = PDFCropper.crop(rendered.image, to: padding) {
                return cropped
            }
        }
        
        // fallback to full image
        return rendered.image
    }
}
