//
//  Models.swift
//  PSLventory
//
//  Created by Rafael Mejía López on 04/08/25.
//

import SwiftUI
import FirebaseFirestore

struct Item: Identifiable, Codable {
    @DocumentID var documentId: String?  // ID del documento Firestore
        
        var id: String?  // Este es el campo 'id' que viene dentro del documento Firestore
        var availableQuantity: Int
        var category: String
        var itemName: String
        var number: Int = 0
        var project: String
        var qr: String
        var description: String
        var subcategories: String
        var totalQuantity: Int
        
        enum CodingKeys: String, CodingKey {
            case id               // campo 'id' dentro del documento
            case availableQuantity
            case category
            case itemName
            case number
            case project
            case qr
            case description
            case subcategories
            case totalQuantity
        }
        
        init(id: String? = nil,
             category: String,
             itemName: String,
             number: Int = 0,
             project: String,
             qr: String,
             subcategories: String,
             totalQuantity: Int,
             description: String = "") {
            
            self.id = id
            self.category = category
            self.itemName = itemName
            self.number = number
            self.project = project
            self.qr = qr
            self.subcategories = subcategories
            self.availableQuantity = totalQuantity
            self.totalQuantity = totalQuantity
            self.description = description
        }
    
}
extension Item {
    var clampedAvailable: Int {
        max(0, min(availableQuantity, totalQuantity))
    }
}

struct Loan: Identifiable, Codable {
    @DocumentID var id: String?
    var itemId: String
    var itemName: String
    var borrowerName: String
    var borrowerEmail: String
    var loanDate: Date
    var returnDate: Date?
    var isActive: Bool
    var notes: String?
    
    init(itemId: String, itemName: String, borrowerName: String, borrowerEmail: String, notes: String? = nil) {
        self.itemId = itemId
        self.itemName = itemName
        self.borrowerName = borrowerName
        self.borrowerEmail = borrowerEmail
        self.loanDate = Date()
        self.returnDate = nil
        self.isActive = true
        self.notes = notes
    }
}
