import SwiftUI

struct MonthlyView: View {
    @Binding var month: Month
    @State private var isAddingNewPurchase = false
    @State private var navigationPath = NavigationPath()
    @EnvironmentObject private var firestoreManager: FirebaseService
    @ObservedObject private var widgetNavigation = WidgetPurchaseNavigation.shared

    private var billIDs: Set<String> { Set(firestoreManager.currentUser.moneyboardBillIDs ?? []) }

    var body: some View {
        NavigationStack(path: $navigationPath) {
            GeometryReader { geometry in
                let compact = geometry.size.height < 560
                let ringSize = max(100, min(350, geometry.size.width - 32, geometry.size.height - (compact ? 280 : 330)))
                VStack(spacing: compact ? 6 : 10) {
                    Text(month.month)
                        .font(compact ? .title2 : .largeTitle)
                        .lineLimit(1).minimumScaleFactor(0.8)
                    MonthlyHeaderView(month: $month, budget: $firestoreManager.currentUser.budget, purchases: $month.purchases, billIDs: billIDs)
                        .frame(height: 12).padding(.vertical, 6)
                    Text("Expense Breakdown").font(.subheadline)
                    RingView(purchases: $month.purchases, month: $month)
                        .frame(width: ringSize, height: ringSize)
                    VStack(spacing: 0) {
                        Spacer(minLength: 0)
                        SummaryView(purchases: $month.purchases, month: $month, budget: $firestoreManager.currentUser.budget, billIDs: billIDs)
                            .fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 0)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
                .padding(16)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .navigationDestination(for: PurchaseStatusFilter.self) { status in
                DetailView(purchases: $month.purchases, month: $month, initialFilter: status, billIDs: billIDs)
            }
            .navigationDestination(for: UUID.self) { id in
                BankPurchaseDestination(purchaseID: id)
            }
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button {
                        isAddingNewPurchase = true
                    } label: {
                        Image(systemName: "plus")
                            .frame(width: 44, height: 44)
                            .contentShape(Rectangle())
                    }.accessibilityLabel("Add purchase")
                }
            }
        }
        .onAppear { openWidgetDestination() }
        .onChange(of: widgetNavigation.destination) { _ in openWidgetDestination() }
        .sheet(isPresented: $isAddingNewPurchase) {
            NewPurchaseSheet(purchases: $month.purchases, isPresenting: $isAddingNewPurchase)
                .environmentObject(firestoreManager)
        }
    }

    private func openWidgetDestination() {
        guard widgetNavigation.destination == .summary else { return }
        navigationPath = NavigationPath()
        navigationPath.append(PurchaseStatusFilter.categorized)
        widgetNavigation.destination = nil
    }
}
