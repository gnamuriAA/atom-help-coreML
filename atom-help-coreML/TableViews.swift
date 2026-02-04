//
//  TableViews.swift
//  atom-help-coreML
//
//  Created by Gowtham, Namuru on 23/01/26.
//

import SwiftUI

struct TableViews: View {
    let tables = PDFTableFinder.getTableData()
    var body: some View {
        VStack {
            Text("Available PDF files along with tables")
                .font(.title)
                
            Text("Total PDFs with tables: \(tables.count)")
                .padding(.bottom, 10)
            
            Text("Tables extracted from PDFs:")
                .font(.headline)
            
            Text("Note: Tables are represented as arrays of rows, where each row is an array of strings.")
                .font(.subheadline)
                
            Text(tables.description)
                .font(.caption)
        }
    }
}

#Preview {
    TableViews()
}
