//
//  Month.swift
//  Thrifty
//
//  Created by Jason Li on 9/9/24.
//

import Foundation
import CryptoKit
import SwiftUI


struct Month: Identifiable, Codable, Equatable {
    let id: UUID
    var month: String
    var budget: Double
    var purchases: [Purchase]
    var startDate: Date
    var endDate: Date
    
    init(id: UUID = UUID(), budget: Double, purchases: [Purchase], startDate: Date, endDate: Date) {
        self.id = id
        self.month = Month.getMonthString(from: startDate)
        self.budget = budget
        self.purchases = purchases
        self.startDate = startDate
        self.endDate = endDate
    }
}

extension Month {
    static func convertDate(for dateString: String) -> Date {
        let dateFormatter = DateFormatter()
        dateFormatter.dateFormat = "MM/dd/yyyy"
        if let date = dateFormatter.date(from: dateString) {
            return date
        } else {
            return Date()
        }
    }
    
    static func getyear(for date: Date) -> String {
        let dateFormatter = DateFormatter()
        dateFormatter.dateFormat = "yyyy"
        return dateFormatter.string(from: date)
    }
}

extension Month {
    static func moneySpent(for month: Month)-> Double {
        return month.purchases.reduce(0) { $0 + $1.cost }
    }
    
    static func backgroundColor(for month: Month)-> Color {
        if(moneySpent(for: month) > month.budget){
            return Theme.pred.mainColor
        } else {
            return Theme.pgreen.mainColor
        }
    }
    
    static func categorySpent(for category: String, in month: Month)-> Double {
        return month.purchases
                .filter { $0.category == category }
                .reduce(0) { $0 + $1.cost }
    }
    
    static func categories(for month: Month) -> [String] {
        Array(Set(month.purchases.map(\.category))).sorted()
    }

    static func degrees(for month: Month) -> [String: Double] {
        let total = moneySpent(for: month)
        var degreeMap: [String: Double] = [:]

        for category in categories(for: month) {
            degreeMap[category] = total > 0 && total.isFinite ? (categorySpent(for: category, in: month) / total) * 360.0 : 0
        }

        return degreeMap
    }
    
    static func startingDegrees(for month: Month) -> [String: Double] {
        let degreeMap: [String: Double] = degrees(for: month)
        var startingMap: [String: Double] = [:]

        var starting: Double = 0.0
        for category in categories(for: month) {
            startingMap[category] = starting
            starting += degreeMap[category] ?? 0.0
        }

        return startingMap
    }
    
    static func getMonthString(from date: Date) -> String {
        let calendar = Calendar.current
        let monthNumber = calendar.component(.month, from: date)

        switch monthNumber {
        case 1:
            return "January"
        case 2:
            return "February"
        case 3:
            return "March"
        case 4:
            return "April"
        case 5:
            return "May"
        case 6:
            return "June"
        case 7:
            return "July"
        case 8:
            return "August"
        case 9:
            return "September"
        case 10:
            return "October"
        case 11:
            return "November"
        case 12:
            return "December"
        default:
            return "Unknown"
        }
    }
    
    
}

extension Month {
    static let sampleData: [Month] =
    [
        Month(budget: 1000.00,
              purchases: Purchase.sampleData1,
              startDate: convertDate(for: "09/01/2024"),
              endDate: convertDate(for: "09/30/2024")),
        Month(budget: 1000.00,
              purchases: Purchase.sampleData2,
              startDate: convertDate(for: "08/01/2024"),
              endDate: convertDate(for: "08/31/2024")),
        Month(budget: 1000.00,
              purchases: Purchase.sampleData3,
              startDate: convertDate(for: "07/01/2024"),
              endDate: convertDate(for: "07/31/2024")),
        Month(budget: 1000.00,
              purchases: Purchase.sampleData4,
              startDate: convertDate(for: "06/01/2024"),
              endDate: convertDate(for: "06/30/2024"))
    ]
}

// Shared statement transport: each Firestore statement document contains a JSON payload.
struct MoneyboardStatement: Codable, Equatable {
    struct Row: Codable, Equatable {
        var date: String
        var name: String
        var amount: Int
        var cat: String?
        var isMonthly: Bool?
    }
    var bank: String
    var card: String
    var close: String
    var rows: [Row]

    var isValid: Bool {
        !bank.isEmpty && bank.count <= 80 && card.range(of: #"^[0-9]{4}$"#, options: .regularExpression) != nil &&
        PaymentDates.isoDate(close) != nil && rows.count <= 5000 && rows.allSatisfy {
            PaymentDates.isoDate($0.date) != nil && !$0.name.isEmpty && $0.name.count <= 300 && (-99_999_999_999...99_999_999_999).contains($0.amount)
        }
    }
}

extension ThriftyUser {
    /// Statement days take precedence; uncovered days retain tracked purchases.
    /// Projection never deletes or mutates either source.
    func statementMonths(now: Date = Date()) -> [Month] {
        let current = String(PaymentDates.isoString(now).prefix(7))
        var grouped: [String: [Purchase]] = [:]
        var classifications: [UUID: Bool] = [:]
        for statement in moneyboardStatements ?? [] where statement.isValid {
            for (index, row) in statement.rows.enumerated() {
                let key = String(row.date.prefix(7))
                guard key < current, let date = PaymentDates.isoDate(row.date) else { continue }
                let category = row.amount < 0 ? "Credits" : (row.cat ?? MoneyboardClassifier.category(for: row.name) ?? "Uncategorized")
                let identity = statement.bank + "|" + statement.card + "|" + statement.close + "|" + String(index) + "|" + row.date + "|" + row.name + "|" + String(row.amount)
                let digest = Array(SHA256.hash(data: Data(identity.utf8)))
                let id = UUID(uuid: (digest[0], digest[1], digest[2], digest[3], digest[4], digest[5], digest[6], digest[7], digest[8], digest[9], digest[10], digest[11], digest[12], digest[13], digest[14], digest[15]))
                var purchase = Purchase(id: id, name: row.name, date: date, cost: Double(row.amount) / 100, category: category)
                purchase.changeCategory(to: category, appearance: categoryAppearance(for: category))
                if let isMonthly = row.isMonthly { classifications[id] = isMonthly }
                grouped[key, default: []].append(purchase)
            }
        }
        return grouped.compactMap { key, purchases in
            guard let start = PaymentDates.isoDate(key + "-01"), let interval = PaymentDates.calendar.dateInterval(of: .month, for: start) else { return nil }
            let previous = months.first { PaymentDates.calendar.isDate($0.startDate, equalTo: start, toGranularity: .month) }
            let stableID = UUID(uuidString: "00000000-0000-0000-0000-" + key.replacingOccurrences(of: "-", with: "").padding(toLength: 12, withPad: "0", startingAt: 0))!
            // Coverage is determined before excluding bills. A statement-only bill
            // day must not bring the tracked copy of that day back into spending.
            let statementDays = Set(purchases.map { PaymentDates.isoString($0.date) })
            let fallback = (previous?.purchases ?? []).filter { purchase in
                let day = PaymentDates.isoString(purchase.date)
                return day.hasPrefix(key + "-") && !statementDays.contains(day)
            }
            let merged = purchases + fallback
            let excluded = monthlyBillIDs(in: merged, classifications: classifications)
            return Month(id: stableID, budget: previous?.budget ?? budget,
                         purchases: merged.filter { !excluded.contains($0.id.uuidString) }, startDate: start,
                         endDate: PaymentDates.calendar.date(byAdding: .day, value: -1, to: interval.end)!)
        }.sorted { $0.startDate > $1.startDate }
    }
}

extension Month {
    static func spendingOutsideBills(_ purchases: [Purchase], billIDs: Set<String>) -> Double {
        purchases.reduce(0) { total, item in
            billIDs.contains(item.id.uuidString) ? total : total + item.cost
        }
    }
}
