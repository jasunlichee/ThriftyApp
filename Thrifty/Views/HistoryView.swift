import SwiftUI

struct HistoryView: View {
    @Binding var months: [Month]
    @EnvironmentObject private var manager: FirebaseService
    @State private var ascending = false

    @State private var statements: [Month] = []
    @State private var loadingStatements = false
    private var projectionInput: HistoryProjectionInput {
        HistoryProjectionInput(statements: manager.currentUser.moneyboardStatements ?? [],
                               budget: manager.currentUser.budget,
                               budgets: months.map(\.budget),
                               appearances: manager.currentUser.categoryAppearances ?? [:],
                               month: String(PaymentDates.isoString(Date()).prefix(7)))
    }
    private var history: [Month] {
        let statementMonths = statements
        let tracked = months.dropFirst().filter { month in
            !statementMonths.contains { Calendar.current.isDate($0.startDate, equalTo: month.startDate, toGranularity: .month) }
        }
        return (statementMonths + tracked).sorted { ascending ? $0.startDate < $1.startDate : $0.startDate > $1.startDate }
    }
    private func isStatement(_ month: Month) -> Bool { statements.contains { $0.id == month.id } }

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVStack(spacing: 14) {
                    if let error = manager.statementSyncError {
                        Text(error).font(.caption).foregroundStyle(.secondary).frame(maxWidth: .infinity, alignment: .leading)
                    }
                    if loadingStatements { ProgressView("Loading statements…") }
                    if history.isEmpty && !loadingStatements {
                        Label("No History", systemImage: "calendar.badge.exclamationmark")
                            .foregroundStyle(.secondary).padding(.vertical, 40)
                    }
                    ForEach(history) { month in
                        NavigationLink {
                            if isStatement(month) {
                                StatementMonthView(month: month)
                            } else {
                                HistoryPurchaseView(month: binding(for: month))
                            }
                        } label: {
                            MonthCard(purchases: .constant(month.purchases), month: .constant(month))
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(16)
            }
            .background(Color(uiColor: .systemGroupedBackground))
            .navigationTitle("Purchase History")
            .task(id: projectionInput) {
                let user = manager.currentUser
                loadingStatements = true
                let worker = Task.detached(priority: .userInitiated) { user.statementMonths() }
                let result = await withTaskCancellationHandler(operation: { await worker.value }, onCancel: { worker.cancel() })
                guard !Task.isCancelled else { return }
                statements = result
                loadingStatements = false
            }
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        Button("Newest first") { ascending = false }
                        Button("Oldest first") { ascending = true }
                    } label: { Label("Sort", systemImage: "arrow.up.arrow.down") }
                }
            }
            .navigationDestination(for: UUID.self) { id in BankPurchaseDestination(purchaseID: id) }
        }
    }

    private func binding(for month: Month) -> Binding<Month> {
        Binding(get: { months.first { $0.id == month.id } ?? month }, set: { updated in
            if let index = months.firstIndex(where: { $0.id == month.id }) { months[index] = updated }
        })
    }
}

private struct StatementMonthView: View {
    let month: Month
    @State private var search = ""
    @State private var sortOption: PurchaseSortOption = .dateDescending
    @State private var category = "All"
    private var categories: [String] { Array(Set(month.purchases.map(\.category))).sorted() }
    private var purchases: [Purchase] {
        month.purchases.filter {
            (category == "All" || $0.category == category) &&
            (search.isEmpty || $0.name.localizedCaseInsensitiveContains(search))
        }.sorted { sortOption.precedes($0, $1) }
    }
    var body: some View {
        ScrollView {
            LazyVStack(spacing: 12) {
                MonthCard(purchases: .constant(month.purchases), month: .constant(month), showsChevron: false)
                ForEach(sortOption.groups(purchases)) { group in
                    if let title = group.title { PurchaseGroupHeading(title: title) }
                    ForEach(group.purchases) { PurchaseCard(purchase: $0).foregroundStyle(.black) }
                }
                if purchases.isEmpty { Text("No matching purchases").foregroundStyle(.secondary).padding() }
            }
            .padding(16)
        }
        .background(Color(uiColor: .systemGroupedBackground))
        .navigationTitle(month.month + " " + Month.getyear(for: month.startDate))
        .navigationBarTitleDisplayMode(.inline)
        .searchable(text: $search, prompt: "Search purchases")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Button("All categories") { category = "All" }
                    ForEach(categories, id: \.self) { value in Button(value) { category = value } }
                } label: { Label("Category", systemImage: "line.3.horizontal.decrease") }
            }
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    ForEach(PurchaseSortOption.allCases) { option in Button(option.title) { sortOption = option } }
                } label: { Label("Sort", systemImage: "arrow.up.arrow.down") }
            }
        }
    }
}

private struct HistoryProjectionInput: Equatable {
    var statements: [MoneyboardStatement]
    var budget: Double
    var budgets: [Double]
    var appearances: [String: CategoryAppearance]
    var month: String
}
