import Foundation

/// Moneyboard stores dates as YYYY-MM-DD and amounts as integer cents.
/// Only payment metadata is used; transactions and raw statement text are ignored.
enum MoneyboardPaymentsImport {
    struct Statement: Decodable {
        var bank: String
        var card: String
        var close: String
        var dueDate: String?
    }
    struct Bill: Decodable {
        var name: String
        var amount: Int
        var day: Int?
        init(from decoder: Decoder) throws {
            var values = try decoder.unkeyedContainer()
            name = try values.decode(String.self)
            amount = try values.decode(Int.self)
            day = values.isAtEnd ? nil : try values.decodeIfPresent(Int.self)
        }
    }
    struct Snapshot: Decodable {
        var statements: [Statement]?
        var fixed: [Bill]?
    }
    struct Report {
        var added = 0
        var updated = 0
        var missingDates = 0
        var message: String { "\(added) added, \(updated) updated. \(missingDates) need a payment date." }
    }
    enum ImportError: LocalizedError {
        case invalid
        var errorDescription: String? { "This file is not a supported Moneyboard payment export. Nothing was imported." }
    }

    static func apply(_ data: Data, to user: inout ThriftyUser, now: Date = Date(), calendar: Calendar = PaymentDates.calendar) throws -> Report {
        guard data.count <= 10_000_000,
              let snapshot = try? JSONDecoder().decode(Snapshot.self, from: data),
              snapshot.statements != nil || snapshot.fixed != nil else { throw ImportError.invalid }
        var items = user.payments ?? []
        var report = Report()
        var latest: [String: Statement] = [:]
        for statement in snapshot.statements ?? [] {
            guard !statement.bank.localizedCaseInsensitiveContains("checking") else { continue }
            guard !statement.bank.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, statement.bank.count <= 60,
                  statement.card.range(of: #"^[0-9]{4}$"#, options: .regularExpression) != nil,
                  PaymentDates.isoDate(statement.close, calendar: calendar) != nil,
                  statement.dueDate == nil || PaymentDates.isoDate(statement.dueDate!, calendar: calendar) != nil else { throw ImportError.invalid }
            let key = statement.bank + "|" + statement.card
            if latest[key] == nil || latest[key]!.close < statement.close { latest[key] = statement }
        }
        for (key, statement) in latest.sorted(by: { $0.key < $1.key }) {
            let due = statement.dueDate
            if let index = items.firstIndex(where: { $0.kind == .card && $0.bank == statement.bank && $0.card == statement.card }) {
                // An older statement must not replace a more recent payment schedule.
                if items[index].statementClose == nil || items[index].statementClose! <= statement.close {
                    items[index].statementClose = statement.close
                    if let due = due { items[index].dueDate = due }
                    items[index].sourceKey = "moneyboard.card|" + key
                    report.updated += 1
                }
            } else {
                items.append(ScheduledPayment(kind: .card, name: "", bank: statement.bank, card: statement.card,
                                              dueDate: due, statementClose: statement.close, sourceKey: "moneyboard.card|" + key))
                report.added += 1
            }
        }
        for bill in snapshot.fixed ?? [] {
            let name = bill.name.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !name.isEmpty, name.count <= 100, bill.amount > 0, bill.amount <= 99_999_999_999,
                  bill.day == nil || (1...31).contains(bill.day!) else { throw ImportError.invalid }
            var due: String?
            if let day = bill.day {
                // Use a 31-day anchor month so shorter months do not lose the intended day.
                var anchor = calendar.dateComponents([.year], from: now)
                anchor.month = 1; anchor.day = day
                due = calendar.date(from: anchor).map { PaymentDates.isoString($0, calendar: calendar) }
            }
            let key = "moneyboard.bill|\(name.lowercased())|\(bill.amount)|\(bill.day ?? 0)"
            if let index = items.firstIndex(where: { $0.sourceKey == key }) {
                items[index].name = name; items[index].amountMinor = bill.amount
                if let due = due { items[index].dueDate = due }
                report.updated += 1
            } else {
                items.append(ScheduledPayment(kind: .recurring, name: name, amountMinor: bill.amount, dueDate: due, sourceKey: key))
                report.added += 1
            }
        }
        guard items.allSatisfy(\.isValid) else { throw ImportError.invalid }
        report.missingDates = items.filter { $0.dueDate == nil }.count
        user.payments = items // Commit only after the complete input validates.
        return report
    }
}
