//
//  FirebaseManager.swift
//  PSLventory
//
//  Created by Rafael Mejía López on 04/08/25.
//
import SwiftUI
import Firebase
import FirebaseFirestore

class FirebaseManager: ObservableObject {
    @Published var items: [Item] = []
    @Published var loans: [Loan] = []
    @Published var isLoading = false
    
    private let db = Firestore.firestore()
    
    init() {
        fetchItems()
        fetchLoans()
    }
    
    func fetchItems() {
        isLoading = true
        db.collection("inventory").addSnapshotListener { snapshot, error in
            DispatchQueue.main.async {
                self.isLoading = false
                if let documents = snapshot?.documents {
                    self.items = documents.compactMap { doc in
                        try? doc.data(as: Item.self)
                    }
                }
            }
        }
    }
    
    func fetchLoans() {
        db.collection("loans").addSnapshotListener { snapshot, error in
            DispatchQueue.main.async {
                if let documents = snapshot?.documents {
                    self.loans = documents.compactMap { doc in
                        try? doc.data(as: Loan.self)
                    }
                }
            }
        }
    }
    
    func addItem(_ item: Item) {
        let db = Firestore.firestore()
        let inventory = db.collection("inventory")
        let newItemRef = inventory.document()
        let counterRef = db.collection("counters").document("inventory")

        db.runTransaction({ (txn, errorPointer) -> Any? in
            // Read counter
            let counterSnap: DocumentSnapshot
            do {
                counterSnap = try txn.getDocument(counterRef)
            } catch let e as NSError {
                errorPointer?.pointee = e
                return nil
            }

            guard let data = counterSnap.data(),
                  let lastNumber = data["lastNumber"] as? Int else {
                // Counter missing: fail the txn to force caller to bootstrap then retry
                errorPointer?.pointee = NSError(
                    domain: "AddItem",
                    code: 1001,
                    userInfo: [NSLocalizedDescriptionKey: "Counter not initialized"]
                )
                return nil
            }

            let nextNumber = lastNumber + 1

            // Update counter
            txn.updateData(["lastNumber": nextNumber], forDocument: counterRef)

            // Build item payload (server is authoritative for number and availableQuantity)
            let now = Timestamp(date: Date())
            let payload: [String: Any] = [
                "itemName": item.itemName,
                "category": item.category,
                "subcategories": item.subcategories,
                "project": item.project,
                "qr": item.qr,
                "description": item.description,
                "totalQuantity": item.totalQuantity,
                "availableQuantity": item.totalQuantity, // start full
                "number": nextNumber,
            ]
            txn.setData(payload, forDocument: newItemRef)
            return nil
        }, completion: { _, error in
            if let error = error {
                // Optional: detect the bootstrap error and guide
                if (error as NSError).code == 1001 {
                    print("Counter not initialized. Run bootstrapInventoryCounterIfNeeded() once and retry.")
                } else {
                    print("Error adding item: \(error)")
                }
            }
        })
    }
    
    func lendItem(itemId: String,
                  itemName: String,
                  borrowerName: String,
                  borrowerEmail: String,
                  notes: String?) {
        let itemRef = db.collection("inventory").document(itemId)
        let loanRef = db.collection("loans").document()
        let now = Timestamp(date: Date())

        let loanDoc: [String: Any] = [
            "itemId": itemId,
            "itemName": itemName,
            "borrowerName": borrowerName,
            "borrowerEmail": borrowerEmail,
            "notes": notes as Any,
            "isActive": true,
            "loanDate": now,
            "returnDate": NSNull()
        ]

        db.runTransaction({ (txn, errorPointer) -> Any? in
            // 1) Read current item
            let snap: DocumentSnapshot
            do {
                snap = try txn.getDocument(itemRef)
            } catch let fetchErr as NSError {
                errorPointer?.pointee = fetchErr
                return nil
            }
            guard let data = snap.data() else {
                errorPointer?.pointee = NSError(
                    domain: "Lend", code: 404,
                    userInfo: [NSLocalizedDescriptionKey: "Item not found"]
                )
                return nil
            }

            let total = (data["totalQuantity"] as? Int) ?? 0
            let available = (data["availableQuantity"] as? Int) ?? 0
            guard available > 0 else {
                errorPointer?.pointee = NSError(
                    domain: "Lend", code: 400,
                    userInfo: [NSLocalizedDescriptionKey: "No units available"]
                )
                return nil
            }

            // 2) Update item + create loan inside the same txn
            txn.updateData(["availableQuantity": max(0, available - 1)], forDocument: itemRef)
            txn.setData(loanDoc, forDocument: loanRef)
            return nil
        }, completion: { _, error in
            if let error = error {
                print("Error lending item: \(error)")
            }
        })
    }
    
    func returnItem(loanId: String) {
        let loanRef = db.collection("loans").document(loanId)

        db.runTransaction({ (txn, errorPointer) -> Any? in
            // 1) Load loan
            let loanSnap: DocumentSnapshot
            do {
                loanSnap = try txn.getDocument(loanRef)
            } catch let err as NSError {
                errorPointer?.pointee = err
                return nil
            }
            guard let loan = loanSnap.data() else {
                errorPointer?.pointee = NSError(
                    domain: "Return", code: 404,
                    userInfo: [NSLocalizedDescriptionKey: "Loan not found"]
                )
                return nil
            }
            if (loan["isActive"] as? Bool) == false {
                return nil // already returned → no-op
            }
            guard let itemId = loan["itemId"] as? String else {
                errorPointer?.pointee = NSError(
                    domain: "Return", code: 400,
                    userInfo: [NSLocalizedDescriptionKey: "Loan missing itemId"]
                )
                return nil
            }

            // 2) Load item
            let itemRef = self.db.collection("inventory").document(itemId)
            let itemSnap: DocumentSnapshot
            do {
                itemSnap = try txn.getDocument(itemRef)
            } catch let err as NSError {
                errorPointer?.pointee = err
                return nil
            }
            guard let item = itemSnap.data() else {
                errorPointer?.pointee = NSError(
                    domain: "Return", code: 404,
                    userInfo: [NSLocalizedDescriptionKey: "Item not found"]
                )
                return nil
            }

            let total = (item["totalQuantity"] as? Int) ?? 0
            let available = (item["availableQuantity"] as? Int) ?? 0

            // 3) Increment item + close loan
            txn.updateData(["availableQuantity": min(available + 1, total)], forDocument: itemRef)
            txn.updateData([
                "isActive": false,
                "returnDate": Timestamp(date: Date())
            ], forDocument: loanRef)

            return nil
        }, completion: { _, error in
            if let error = error {
                print("Error returning item: \(error)")
            }
        })
    }
}
