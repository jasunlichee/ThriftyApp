//
//  Purchase.swift
//  Thrifty
//
//  Created by Jason Li on 9/9/24.
//

import Foundation

struct Purchase: Identifiable, Codable, Equatable {
    let id: UUID
    var name: String
    var date: Date
    var cost: Double
    var category: String
    var icon: String
    // Retained only for round-trip compatibility with saved purchases; tags have no UI.
    var tags: [String]?
    var theme: Theme
    
    init(id: UUID = UUID(), name: String, date: Date, cost: Double, category: String) {
        self.id = id
        self.name = name
        self.date = date
        self.cost = cost
        self.category = category
        self.icon = Self.icon(for: category)
        self.theme = Self.theme(for: category)
    }
}

/*
 Travel: Lavender
 Dining: Seafoam
 Gas: Poppy
 Grocery: Buttercup
 Entertainment: Yellow
 Subscriptions: Orange
 */

extension Purchase {
    static func theme(for category: String) -> Theme {
        CategoryAppearance.defaultAppearance(for: category).theme
    }
    
    static func icon(for category: String) -> String {
        CategoryAppearance.defaultAppearance(for: category).icon
    }
    
    mutating func changeCategory(to newCategory: String, appearance: CategoryAppearance? = nil){
        self.category = newCategory
        self.icon = appearance?.icon ?? Purchase.icon(for: newCategory)
        self.theme = appearance?.theme ?? Purchase.theme(for: newCategory)
    }
    
    static func toString(for amount: Double)-> String{
        return String(format: "%.2f", amount)
    }
    
    var isUncategorized: Bool {
        category.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ||
            category.caseInsensitiveCompare("Uncategorized") == .orderedSame
    }

    static func validAmount(_ text: String, allowZero: Bool = false) -> Double? {
        // A plain decimal amount; never accept partial parses, exponents or nonfinite values.
        let value = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard value.range(of: #"^[0-9]+(?:\.[0-9]{1,2})?$"#, options: .regularExpression) != nil,
              let amount = Double(value), amount.isFinite, (allowZero ? amount >= 0 : amount > 0),
              amount <= 999_999_999.99 else { return nil }
        return amount
    }

    func isValid(amount: Double?) -> Bool {
        guard let amount = amount else { return false }
        return !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
            !category.isEmpty && amount.isFinite && amount > 0 && amount <= 999_999_999.99
    }

    static var emptyPurchase: Purchase {
        Purchase(name: "", date: Date(), cost: 0.00, category: "")
    }
    
    static var categories: [String] {
        ["Travel", "Dining", "Transport", "Grocery", "Leisure", "Monthly"]
    }
    
    
}


enum PurchaseStatusFilter: String, CaseIterable, Identifiable, Hashable {
    case categorized = "Categorized"
    case uncategorized = "Uncategorized"

    var id: String { rawValue }
    func includes(_ purchase: Purchase) -> Bool {
        self == .uncategorized ? purchase.isUncategorized : !purchase.isUncategorized
    }
}

struct CategoryAppearance: Codable, Equatable {
    var icon: String
    var theme: Theme
    var isCustom: Bool? = nil
    var colorHex: String? = nil

    static func validHex(_ value: String?) -> String? {
        guard let value, value.range(of: #"^#[0-9A-Fa-f]{6}$"#, options: .regularExpression) != nil else { return nil }
        return value.uppercased()
    }
    var hex: String { Self.validHex(colorHex) ?? theme.hex }
    var prefersLightText: Bool {
        let value = UInt32(hex.dropFirst(), radix: 16)!
        let channels = [Double((value >> 16) & 255), Double((value >> 8) & 255), Double(value & 255)].map { channel -> Double in
            let value = channel / 255
            return value <= 0.04045 ? value / 12.92 : pow((value + 0.055) / 1.055, 2.4)
        }
        return channels[0] * 0.2126 + channels[1] * 0.7152 + channels[2] * 0.0722 < 0.179
    }

    static let icons = ["tag", "airplane", "fork.knife", "fuelpump", "cart", "bag", "calendar",
                        "pawprint", "house", "heart", "cross.case", "book", "graduationcap",
                        "gift", "gamecontroller", "figure.walk", "dumbbell", "cup.and.saucer",
                        "car", "bus", "tram", "bicycle", "leaf", "wrench.and.screwdriver",
                        "tshirt", "music.note", "camera", "desktopcomputer", "phone", "briefcase", "bolt", "sparkles", "creditcard", "banknote", "shield", "drop", "lightbulb", "building.columns", "percent", "globe", "ticket", "sportscourt", "basket", "shippingbox", "person", "scissors", "hands.sparkles", "heart.circle", "star", "arrow.uturn.backward"]

    static let defaults: [String: Self] = [
        "Travel": Self(icon: "airplane", theme: .pblue),
        "Dining": Self(icon: "fork.knife", theme: .pcream),
        "Transport": Self(icon: "fuelpump", theme: .pred),
        "Grocery": Self(icon: "cart", theme: .pgreen),
        "Leisure": Self(icon: "bag", theme: .pyellow),
        "Monthly": Self(icon: "calendar", theme: .plavender),
        "Housing": Self(icon: "house", theme: .sand),
        "Utilities": Self(icon: "lightbulb", theme: .amber),
        "Taxes": Self(icon: "percent", theme: .slate),
        "Payments": Self(icon: "building.columns", theme: .teal),
        "Insurance": Self(icon: "shield", theme: .sky),
        "Health": Self(icon: "cross.case", theme: .rose),
        "Pokémon": Self(icon: "sparkles", theme: .magenta),
        "Entertainment": Self(icon: "gamecontroller", theme: .violet),
        "Collectibles": Self(icon: "star", theme: .peach),
        "Services": Self(icon: "desktopcomputer", theme: .indigo),
        "Groceries": Self(icon: "cart", theme: .pgreen),
        "Shopping": Self(icon: "bag", theme: .cyan),
        "Education": Self(icon: "graduationcap", theme: .pblue),
        "Personal care": Self(icon: "scissors", theme: .mint),
        "Donations": Self(icon: "heart", theme: .rose),
        "Other": Self(icon: "shippingbox", theme: .cocoa),
        "Uncategorized": Self(icon: "tag", theme: .slate),
        "Credits": Self(icon: "arrow.uturn.backward", theme: .teal)
    ]

    func resolved(for category: String) -> Self {
        if isCustom != true, Self.validHex(colorHex) == nil, icon == "tag", theme == .porange, let value = Self.defaults[category] { return value }
        return self
    }

    static func defaultAppearance(for category: String) -> Self {
        if let value = defaults[category] { return value }
        var hash: UInt32 = 2166136261
        for byte in category.lowercased().utf8 { hash = (hash ^ UInt32(byte)) &* 16777619 }
        let stablePalette = Array(Theme.allCases.prefix(22))
        return Self(icon: "tag", theme: stablePalette[Int(hash) % stablePalette.count])
    }
}

extension Purchase {
    static let sampleData1: [Purchase] =
    [
        Purchase(name: "Netflix",
                 date: Month.convertDate(for: "09/16/2024"),
                 cost: 15.99,
                 category: "Monthly"),
        Purchase(name: "Costco",
                 date: Month.convertDate(for: "09/13/2024"),
                 cost: 95.24,
                 category: "Transport"),
        Purchase(name: "Chipotle",
                 date: Month.convertDate(for: "09/01/2024"),
                 cost: 11.98,
                 category: "Dining"),
        Purchase(name: "Pop Mart",
                 date: Month.convertDate(for: "09/12/2024"),
                 cost: 14.99,
                 category: "Leisure"),
        Purchase(name: "Burger Barn",
                 date: Month.convertDate(for: "09/11/2024"),
                 cost: 13.99,
                 category: "Dining"),
        Purchase(name: "iPhone",
                 date: Month.convertDate(for: "09/13/2024"),
                 cost: 799.99,
                 category: "Leisure"),
        
    ]
    
    static let sampleData2: [Purchase] =
    [
        Purchase(name: "Netflix",
                 date: Month.convertDate(for: "08/16/2024"),
                 cost: 15.99,
                 category: "Monthly"),
        Purchase(name: "Doordash",
                 date: Month.convertDate(for: "08/01/2024"),
                 cost: 24.99,
                 category: "Dining"),
        Purchase(name: "Costco",
                 date: Month.convertDate(for: "08/30/2024"),
                 cost: 84.25,
                 category: "Transport"),
    
    ]
    
    static let sampleData3: [Purchase] =
    [
        Purchase(name: "Netflix",
                 date: Month.convertDate(for: "07/16/2024"),
                 cost: 15.99,
                 category: "Monthly"),
        Purchase(name: "Legoland",
                 date: Month.convertDate(for: "07/03/2024"),
                 cost: 93.24,
                 category: "Leisure"),
        Purchase(name: "SD Zoo",
                 date: Month.convertDate(for: "07/04/2024"),
                 cost: 84.34,
                 category: "Leisure"),
        Purchase(name: "HMart",
                 date: Month.convertDate(for: "07/28/2024"),
                 cost: 34.68,
                 category: "Grocery"),
        Purchase(name: "MacBook Pro",
                 date: Month.convertDate(for: "06/11/2024"),
                 cost: 2399,
                 category: "Leisure"),
    ]
    
    static let sampleData4: [Purchase] =
    [
        Purchase(name: "Netflix",
                 date: Month.convertDate(for: "06/16/2024"),
                 cost: 15.99,
                 category: "Monthly"),
        Purchase(name: "Switch Game",
                 date: Month.convertDate(for: "06/03/2024"),
                 cost: 59.99,
                 category: "Leisure"),
        Purchase(name: "Chipotle",
                 date: Month.convertDate(for: "06/23/2024"),
                 cost: 11.98,
                 category: "Dining"),
        Purchase(name: "HMart",
                 date: Month.convertDate(for: "06/08/2024"),
                 cost: 34.68,
                 category: "Grocery"),
        Purchase(name: "McDonalds",
                 date: Month.convertDate(for: "06/19/2024"),
                 cost: 12.99,
                 category: "Dining"),
        Purchase(name: "Car Wash",
                 date: Month.convertDate(for: "06/11/2024"),
                 cost: 15.99,
                 category: "Transport"),
        
    
    
    ]
}


enum PurchaseSortOption: String, CaseIterable, Identifiable {
    case dateDescending, dateAscending, costDescending, costAscending, categoryAscending, categoryDescending
    var id: String { rawValue }
    var title: String {
        switch self {
        case .dateDescending: return "Date: newest first"
        case .dateAscending: return "Date: oldest first"
        case .costDescending: return "Price: highest first"
        case .costAscending: return "Price: lowest first"
        case .categoryAscending: return "Category: A–Z"
        case .categoryDescending: return "Category: Z–A"
        }
    }
    func precedes(_ first: Purchase, _ second: Purchase) -> Bool {
        switch self {
        case .dateDescending: return first.date == second.date ? first.id.uuidString < second.id.uuidString : first.date > second.date
        case .dateAscending: return first.date == second.date ? first.id.uuidString < second.id.uuidString : first.date < second.date
        case .costDescending: return first.cost == second.cost ? first.name < second.name : first.cost > second.cost
        case .costAscending: return first.cost == second.cost ? first.name < second.name : first.cost < second.cost
        case .categoryAscending: return first.category == second.category ? first.date > second.date : first.category.localizedStandardCompare(second.category) == .orderedAscending
        case .categoryDescending: return first.category == second.category ? first.date > second.date : first.category.localizedStandardCompare(second.category) == .orderedDescending
        }
    }
}

struct PurchaseGroup: Identifiable {
    var id: String
    var title: String?
    var purchases: [Purchase]
}

extension PurchaseSortOption {
    func groups(_ purchases: [Purchase], calendar: Calendar = PaymentDates.calendar) -> [PurchaseGroup] {
        let sorted = purchases.sorted { precedes($0, $1) }
        if self == .costAscending || self == .costDescending {
            return sorted.isEmpty ? [] : [PurchaseGroup(id: "all", title: nil, purchases: sorted)]
        }
        let formatter = DateFormatter()
        formatter.calendar = calendar
        formatter.timeZone = calendar.timeZone
        formatter.setLocalizedDateFormatFromTemplate("MMM d")
        var groups: [PurchaseGroup] = []
        for purchase in sorted {
            let byCategory = self == .categoryAscending || self == .categoryDescending
            let key = byCategory ? purchase.category : PaymentDates.isoString(purchase.date, calendar: calendar)
            if groups.last?.id == key { groups[groups.count - 1].purchases.append(purchase) }
            else { groups.append(PurchaseGroup(id: key, title: byCategory ? purchase.category : formatter.string(from: purchase.date), purchases: [purchase])) }
        }
        return groups
    }
}
