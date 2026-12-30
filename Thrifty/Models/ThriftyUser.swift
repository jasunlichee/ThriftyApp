//
//  User.swift
//  Thrifty
//
//  Created by Jason Li on 9/24/24.
//

import Foundation


// Value semantics let FirebaseService's @Published property observe nested edits.
struct ThriftyUser: Identifiable, Codable {
    let id: String
    var email: String
    var billingCycle: Date
    var cycleSet: Bool
    var months: [Month]
    // Optional on disk so accounts created before custom categories still decode.
    var customCategories: [String]?
    var removedCategories: [String]?
    var categoryAppearances: [String: CategoryAppearance]?
    var budget: Double
    // Firestore does not support arrays directly nested inside arrays.
    var moneyboardRulesJSON: String?
    var moneyboardBillIDs: [String]?
    var moneyboardMerchantDefaults: [[String]]? {
        get {
            guard let json = moneyboardRulesJSON else { return nil }
            return try? JSONDecoder().decode([[String]].self, from: Data(json.utf8))
        }
        set {
            moneyboardRulesJSON = newValue.flatMap { try? JSONEncoder().encode($0) }.map { String(decoding: $0, as: UTF8.self) }
        }
    }
    var moneyboardStatements: [MoneyboardStatement]?
    var payments: [ScheduledPayment]?
    var paymentRemindersEnabled: Bool?

    var categories: [String] {
        var seen = Set<String>()
        return (Purchase.categories + (customCategories ?? []) + ["Uncategorized"]).filter {
            !(removedCategories ?? []).contains($0) && seen.insert($0.lowercased()).inserted
        }
    }

    func categoryAppearance(for category: String) -> CategoryAppearance {
        (categoryAppearances?[category] ?? .defaultAppearance(for: category)).resolved(for: category)
    }

    private func validCategoryName(_ input: String, excluding oldName: String? = nil) -> String? {
        let name = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty, name.count <= 40,
              !name.unicodeScalars.contains(where: CharacterSet.controlCharacters.contains),
              name.caseInsensitiveCompare("All") != .orderedSame,
              !categories.contains(where: { $0 != oldName && $0.caseInsensitiveCompare(name) == .orderedSame }) else { return nil }
        return name
    }

    @discardableResult
    mutating func addCategory(_ input: String, appearance: CategoryAppearance? = nil) -> Bool {
        guard let name = validCategoryName(input) else { return false }
        removedCategories = (removedCategories ?? []).filter { $0.caseInsensitiveCompare(name) != .orderedSame }
        let canonical = Purchase.categories.first { $0.caseInsensitiveCompare(name) == .orderedSame } ?? name
        if Purchase.categories.contains(canonical) {
            removedCategories = (removedCategories ?? []).filter { $0 != canonical }
        } else {
            customCategories = (customCategories ?? []) + [canonical]
        }
        if let appearance = appearance { setCategoryAppearance(appearance, for: canonical) }
        return true
    }

    @discardableResult
    mutating func updateCategory(_ oldName: String, name input: String, appearance: CategoryAppearance) -> Bool {
        guard categories.contains(oldName), CategoryAppearance.icons.contains(appearance.icon),
              let name = validCategoryName(input, excluding: oldName),
              oldName != "Uncategorized" || name == oldName else { return false }
        if name != oldName {
            customCategories = (customCategories ?? []).filter { $0 != oldName }
            removedCategories = Array(Set((removedCategories ?? []) + [oldName])).sorted()
            if Purchase.categories.contains(name) {
                removedCategories = (removedCategories ?? []).filter { $0 != name }
            } else {
                customCategories = (customCategories ?? []) + [name]
            }
            categoryAppearances?.removeValue(forKey: oldName)
            for month in months.indices {
                for purchase in months[month].purchases.indices where months[month].purchases[purchase].category == oldName {
                    months[month].purchases[purchase].changeCategory(to: name, appearance: appearance)
                }
            }
        }
        setCategoryAppearance(appearance, for: name)
        return true
    }

    mutating func setCategoryAppearance(_ appearance: CategoryAppearance, for name: String) {
        let appearance = appearance.resolved(for: name)
        guard categories.contains(name), CategoryAppearance.icons.contains(appearance.icon) else { return }
        categoryAppearances = categoryAppearances ?? [:]
        categoryAppearances?[name] = appearance
        for month in months.indices {
            for purchase in months[month].purchases.indices where months[month].purchases[purchase].category == name {
                months[month].purchases[purchase].changeCategory(to: name, appearance: appearance)
            }
        }
    }

    mutating func removeCategory(_ name: String) {
        guard name != "Uncategorized", categories.contains(name) else { return }
        customCategories = (customCategories ?? []).filter { $0 != name }
        removedCategories = Array(Set((removedCategories ?? []) + [name])).sorted()
        categoryAppearances?.removeValue(forKey: name)
        let fallback = categoryAppearance(for: "Uncategorized")
        for monthIndex in months.indices {
            for index in months[monthIndex].purchases.indices where months[monthIndex].purchases[index].category == name {
                months[monthIndex].purchases[index].changeCategory(to: "Uncategorized", appearance: fallback)
            }
        }
    }

    @discardableResult
    mutating func ensureCurrentMonth(at date: Date = Date(), calendar: Calendar = .current) -> Bool {
        if let index = months.firstIndex(where: { calendar.isDate($0.startDate, equalTo: date, toGranularity: .month) }) {
            guard index != 0 else { return false }
            months.insert(months.remove(at: index), at: 0)
        } else {
            guard let interval = calendar.dateInterval(of: .month, for: date) else { return false }
            let lastDay = calendar.date(byAdding: .day, value: -1, to: interval.end) ?? interval.start
            months.insert(Month(budget: budget, purchases: [], startDate: interval.start, endDate: lastDay), at: 0)
        }
        return true
    }

    init(id: String, email: String, billingCycle: Date, months: [Month] = [], budget: Double) {
        self.id = id
        self.email = email
        self.billingCycle = billingCycle
        self.cycleSet = false
        self.months = months
        self.budget = budget
        self.payments = []
        self.paymentRemindersEnabled = false
    }
}

extension ThriftyUser {
    static let sampleUser: ThriftyUser = ThriftyUser(id: "0", email: "sample@gmail.com", billingCycle: Date(), months: [], budget: 1000.00)
}
