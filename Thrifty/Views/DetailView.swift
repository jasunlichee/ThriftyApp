import SwiftUI

struct DetailView: View {
    @Binding var purchases: [Purchase]
    @Binding var month: Month
    var billIDs: Set<String>
    var hidesBillPurchases: Bool
    @State private var statusFilter: PurchaseStatusFilter
    @State private var filteredCategory = "All"
    @State private var sortOption: PurchaseSortOption = .dateDescending
    @State private var searchText = ""
    @State private var selectedPurchaseID: UUID?
    @State private var showingPurchaseEditor = false
    @EnvironmentObject private var firestoreManager: FirebaseService

    init(purchases: Binding<[Purchase]>, month: Binding<Month>, initialFilter: PurchaseStatusFilter = .categorized, billIDs: Set<String> = [], hidesBillPurchases: Bool = false) {
        _purchases = purchases
        _month = month
        self.billIDs = billIDs
        self.hidesBillPurchases = hidesBillPurchases
        _statusFilter = State(initialValue: initialFilter)
    }

    private var categories: [String] {
        Array(Set(listedPurchases.filter { !$0.isUncategorized }.map(\.category))).sorted()
    }
    private var listedPurchases: [Purchase] {
        hidesBillPurchases ? purchases.filter { !billIDs.contains($0.id.uuidString) } : purchases
    }
    private var visiblePurchases: [Purchase] {
        listedPurchases.filter {
            statusFilter.includes($0) &&
            (filteredCategory == "All" || $0.category == filteredCategory) &&
            (searchText.isEmpty || $0.name.localizedCaseInsensitiveContains(searchText))
        }.sorted { sortOption.precedes($0, $1) }
    }
    private var emptyMessage: String {
        if !searchText.isEmpty { return "No matching purchases" }
        return statusFilter == .uncategorized ? "No uncategorized purchases" : "No categorized purchases"
    }

    var body: some View {
        List {
            MonthCard(purchases: $purchases, month: $month, showsChevron: false,
                      spendingOverride: Month.spendingOutsideBills(purchases, billIDs: billIDs),
                      showsBudgetDifference: !Calendar.current.isDate(month.startDate, equalTo: Date(), toGranularity: .month),
                      budgetOverride: firestoreManager.currentUser.monthlyBudget(for: month))
                .listRowBackground(Color.clear)
                .listRowSeparator(.hidden)
                .listRowInsets(EdgeInsets(top: 12, leading: 16, bottom: 8, trailing: 16))
            Picker("Purchase status", selection: $statusFilter) {
                ForEach(PurchaseStatusFilter.allCases) { status in Text(status.rawValue).tag(status) }
            }
            .pickerStyle(.segmented)
            .accessibilityIdentifier("purchases.status")
            .listRowBackground(Color.clear)
            .listRowSeparator(.hidden)
            .listRowInsets(EdgeInsets(top: 4, leading: 16, bottom: 12, trailing: 16))
                if visiblePurchases.isEmpty {
                    Label(emptyMessage, systemImage: "cart.badge.questionmark")
                }
                ForEach(sortOption.groups(visiblePurchases)) { group in
                    Section {
                        ForEach(group.purchases) { purchase in
                            Button {
                                selectedPurchaseID = purchase.id
                                showingPurchaseEditor = true
                            } label: {
                                PurchaseCard(purchase: purchase, showsChevron: true)
                            }
                            .buttonStyle(.plain)
                            .listRowBackground(Color.clear)
                            .listRowSeparator(.hidden)
                            .listRowInsets(EdgeInsets(top: 6, leading: 16, bottom: 6, trailing: 16))
                        }
                        .onDelete { offsets in
                            let ids = Set(offsets.map { group.purchases[$0].id })
                            purchases.removeAll { ids.contains($0.id) }
                            firestoreManager.saveData()
                        }
                    } header: {
                        if let title = group.title { PurchaseGroupHeading(title: title) }
                    }
                }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .background(Color(.systemGroupedBackground))
        .navigationDestination(isPresented: $showingPurchaseEditor) {
            if let selectedPurchaseID { BankPurchaseDestination(purchaseID: selectedPurchaseID) }
        }
        .navigationTitle("Purchases")
        .searchable(text: $searchText, placement: .navigationBarDrawer(displayMode: .automatic), prompt: "Search purchases")
        .toolbar {
            if statusFilter == .categorized {
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        Button("All categories") { filteredCategory = "All" }
                        ForEach(categories, id: \.self) { category in
                            Button { filteredCategory = category } label: {
                                Label(category, systemImage: firestoreManager.currentUser.categoryAppearance(for: category).icon)
                            }
                        }
                    } label: {
                        Label("Category", systemImage: "ellipsis.circle")
                    }
                }
            }
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    ForEach(PurchaseSortOption.allCases) { option in
                        Button(option.title) { sortOption = option }
                    }
                } label: {
                    Label("Sort", systemImage: "arrow.up.arrow.down")
                }
            }
        }
        .onChange(of: statusFilter) { _ in filteredCategory = "All" }
        .onChange(of: categories) { values in
            if !values.contains(filteredCategory) { filteredCategory = "All" }
        }
    }

}

struct PurchaseGroupHeading: View {
    let title: String
    var body: some View {
        HStack(spacing: 10) {
            Text(title).font(.caption.weight(.semibold)).textCase(nil)
            Rectangle().fill(Color.secondary.opacity(0.25)).frame(height: 0.5)
        }
        .foregroundStyle(.secondary)
        .padding(.top, 10).padding(.bottom, 4)
        .accessibilityAddTraits(.isHeader)
    }
}
