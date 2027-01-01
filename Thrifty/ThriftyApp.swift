//
//  ThriftyApp.swift
//  Thrifty
//
//  Created by Jason Li on 9/9/24.
//

import SwiftUI
import Firebase
import FirebaseAuth
import FirebaseFirestore
import GoogleSignIn
import UserNotifications



@main
struct ThriftyApp: App {
    @AppStorage("thrifty.nightMode") private var nightMode = false
    @UIApplicationDelegateAdaptor(AppDelegate.self) var delegate

    var body: some Scene {
        WindowGroup {
            Group {
            if ThriftyDemoLaunch.isEnabled {
                ThriftyDemoView()
            } else if ChasePOCLaunch.isEnabled {
                NavigationStack { ChaseNotificationSetupView() }
            } else {
                ThriftyAccountView()
            }
            }
            .preferredColorScheme(nightMode ? .dark : .light)
        }
    }
}

// Instantiate the existing account flow only outside isolated local POC/test launches.
private struct ThriftyAccountView: View {
    @StateObject private var googleVM = GoogleVM()
    @StateObject private var appleVM = AppleVM()
    @StateObject var firestoreManager = FirebaseService()
    @StateObject private var vm = ProfileVM()
    
    @State private var loggedIn = false
    @State private var billingCycle: Date = Date()
    @State private var cycleSet: Bool = false

    @State private var tabGeneration: [Int: Int] = [:]
    @State private var selection: Int = 1
    @State private var budget: Double = 0.0
    
    @State private var isLoading = true
    @Environment(\.scenePhase) private var scenePhase
    @ObservedObject private var bankNavigation = BankPurchaseNavigation.shared
    @ObservedObject private var paymentNavigation = PaymentNavigation.shared
    
    var body: some View {
        Group {
            if firestoreManager.isLoading {
                LoadingView()
            } else if firestoreManager.loggedIn && !firestoreManager.currentUser.months.isEmpty {
                
                //$firestoreManager.currentUser.months
                
                TabView (selection: $selection){
                    MonthlyView(month: $firestoreManager.currentUser.months[0])
                    .id(tabGeneration[1, default: 0])
                    .environmentObject(firestoreManager)
                    .tabItem {
                        Image(systemName: "house")
                    }
                    .tag(1)
                    .toolbar(.visible, for: .tabBar)
                    
                    HistoryView(months: $firestoreManager.currentUser.months)
                    .id(tabGeneration[2, default: 0])
                    .tabItem {
                        Image(systemName: "clock")
                    }
                    .tag(2)
                    .toolbar(.visible, for: .tabBar)
                    
                    ProfileView(loggedIn: $loggedIn, billingCycle: $firestoreManager.currentUser.billingCycle, isLoading: $isLoading)
                    .id(tabGeneration[3, default: 0])
                    .environmentObject(firestoreManager)
                    .environmentObject(googleVM)
                    .environmentObject(appleVM)
                    .tabItem {
                        Image(systemName: "person")
                    }
                    .tag(3)
                    .toolbar(.visible, for: .tabBar)
                }
                .environmentObject(firestoreManager)
                .onChange(of: selection) { tabGeneration[$0, default: 0] += 1 }
                .onAppear { firestoreManager.refreshForActiveScene() }
                .onChange(of: scenePhase) { if $0 == .active { firestoreManager.refreshForActiveScene() } }
                .onReceive(NotificationCenter.default.publisher(for: .bankCaptureArrived)) { _ in
                    if scenePhase == .active { firestoreManager.importCapturedBankPurchases() }
                }
                .sheet(item: $bankNavigation.destination) { destination in
                    NavigationStack {
                        BankPurchaseDestination(purchaseID: destination.id).environmentObject(firestoreManager)
                    }
                }
                .safeAreaInset(edge: .top) {
                    if let error = firestoreManager.saveError ?? firestoreManager.bankCaptureError {
                        HStack {
                            Text(error).font(.caption)
                            Button("Retry") { firestoreManager.saveData(); firestoreManager.importCapturedBankPurchases() }
                        }.padding(8).background(Theme.pcream.mainColor).foregroundColor(.black)
                    }
                }
                .sheet(isPresented: $paymentNavigation.showPayments) {
                    NavigationStack {
                        PaymentsView().environmentObject(firestoreManager)
                            .toolbar {
                                ToolbarItem(placement: .cancellationAction) {
                                    Button("Close") { paymentNavigation.showPayments = false }
                                }
                            }
                    }
                }
            } else if let error = firestoreManager.loadError {
                VStack(spacing: 16) {
                    Text(error).multilineTextAlignment(.center)
                    Button("Try again") { firestoreManager.checkAuthenticationStatus() }
                    Button("Sign out") {
                        try? firestoreManager.logOut()
                        firestoreManager.loadError = nil
                    }
                }.padding()
            } else {
                LoginView(loggedIn: $loggedIn)
                    .environmentObject(googleVM)
                    .environmentObject(appleVM)
                    .environmentObject(firestoreManager)
                    .onDisappear{
                        //firestoreManager.checkAuthenticationStatus()
                        print("Init")
                    }

                
            }
        }
        .onOpenURL { url in
            if WidgetPurchaseNavigation.shared.open(url) { selection = 1 }
        }
    }

}

class AppDelegate: NSObject, UIApplicationDelegate {
  func application(_ application: UIApplication,
                   didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey : Any]? = nil) -> Bool {
      guard !ChasePOCLaunch.isEnabled && !ThriftyDemoLaunch.isEnabled else { return true }
      FirebaseApp.configure()
      UNUserNotificationCenter.current().delegate = self
      NotificationsManager.shared.requestPermission()
    return true
  }
}



// A debug-only, local preview for UI verification without any account or Firebase access.
enum ThriftyDemoLaunch {
    static var isEnabled: Bool {
        #if DEBUG || THRIFTY_LOCAL_CHASE_POC
        return ProcessInfo.processInfo.arguments.contains("--thrifty-demo")
        #else
        return false
        #endif
    }
}

private struct ThriftyDemoView: View {
    @StateObject private var manager = FirebaseService(previewUser: Self.demoUser)
    @State private var demoSelection = 1
    @State private var demoTabGeneration: [Int: Int] = [:]
    @State private var lastSetupURL = ""
    @State private var preparedBankFixture = false
    private var isBankFixture: Bool { ProcessInfo.processInfo.arguments.contains("--thrifty-bank-ui-fixtures") }
    private var isReadmeFixture: Bool { ProcessInfo.processInfo.arguments.contains("--thrifty-readme-fixtures") }

    private static var demoUser: ThriftyUser {
        let email = ProcessInfo.processInfo.arguments.contains("--thrifty-test-account") ? NotificationTestAccess.email : "demo@example.com"
        var user = ThriftyUser(id: "local-demo", email: email, billingCycle: Date(), budget: 1000)
        user.ensureCurrentMonth()
        let purchase = Purchase(name: "SYNTHETIC CAFE", date: Date(), cost: 12.34, category: "Dining")
        user.months[0].purchases = [purchase]
        if ProcessInfo.processInfo.arguments.contains("--thrifty-ring-ui-fixtures") {
            user.months[0].purchases.append(Purchase(name: "SYNTHETIC TRAVEL", date: Date(), cost: 12.34, category: "Travel"))
        }
        if ProcessInfo.processInfo.arguments.contains("--thrifty-history-performance-fixtures") {
            let rows = (0..<1500).map { index in
                let month = index % 10 + 1
                return MoneyboardStatement.Row(date: String(format: "2026-%02d-15", month),
                    name: "SYNTHETIC STATEMENT", amount: month.isMultiple(of: 2) ? 100 : 1000, cat: "Dining")
            }
            user.moneyboardStatements = [MoneyboardStatement(bank: "Chase", card: "0000", close: "2026-12-01", rows: rows)]
        }
        if ProcessInfo.processInfo.arguments.contains("--thrifty-readme-fixtures") {
            user.addCategory("Shopping", appearance: CategoryAppearance(icon: "bag", theme: .cyan, isCustom: true))
            user.addCategory("Fitness", appearance: CategoryAppearance(icon: "heart", theme: .ocean, isCustom: true))
            let calendar = Calendar.current
            let start = calendar.dateInterval(of: .month, for: Date())!.start
            let examples: [(String, Double, String)] = [
                ("Corner Cafe", 18.50, "Dining"), ("City Market", 84.20, "Grocery"),
                ("Metro Transit", 36, "Travel"), ("Bright Books", 28, "Shopping"),
                ("Neighborhood Gym", 45, "Fitness"), ("Movie Night", 24, "Leisure"),
                ("Cloud Storage", 9.99, "Monthly"), ("Weekend Stay", 220, "Travel"),
                ("Local Bakery", 12.80, "Dining"), ("New merchant", 16.75, "Uncategorized")
            ]
            user.months[0].purchases = examples.enumerated().map { index, value in
                Purchase(name: value.0, date: calendar.date(byAdding: .day, value: -(index / 3), to: Date())!,
                         cost: value.1, category: value.2)
            }
            var rows: [MoneyboardStatement.Row] = []
            for offset in 1...4 {
                let month = calendar.date(byAdding: .month, value: -offset, to: start)!
                for (index, item) in examples.prefix(8).enumerated() {
                    let day = calendar.date(byAdding: .day, value: 20 - index / 2, to: month)!
                    let cents = Int((item.1 * (offset.isMultiple(of: 2) ? 2.4 : 1.0) * 100).rounded())
                    rows.append(.init(date: PaymentDates.isoString(day), name: item.0, amount: cents, cat: item.2))
                }
            }
            user.moneyboardStatements = [MoneyboardStatement(bank: "Example Bank", card: "0000",
                close: PaymentDates.isoString(start), rows: rows)]
            let due = PaymentDates.isoString(calendar.date(byAdding: .day, value: 7, to: Date())!)
            user.payments = [
                ScheduledPayment(kind: .card, name: "Everyday card", bank: "Example Bank", card: "0000", amountMinor: 28450, dueDate: due),
                ScheduledPayment(kind: .card, name: "Travel card", bank: "Example Bank", card: "1111", amountMinor: 12500, dueDate: due),
                ScheduledPayment(kind: .recurring, name: "Music subscription", amountMinor: 1099, dueDate: due),
                ScheduledPayment(kind: .recurring, name: "Gym membership", amountMinor: 4500, dueDate: due),
                ScheduledPayment(kind: .recurring, name: "Cloud storage", amountMinor: 299, dueDate: due)
            ]
            user.paymentRemindersEnabled = true
        }
        if ProcessInfo.processInfo.arguments.contains("--thrifty-monthlies-fixtures") {
            user.moneyboardMonthliesJSON = #"{"version":1,"entries":[{"id":"planned:rent","origin":"planned","name":"Rent","amountMinor":200000,"day":1,"category":"Housing"},{"id":"planned:car","origin":"planned","name":"Tesla Car Payment","amountMinor":98000,"day":15,"logo":"tesla"},{"id":"detected:netflix","origin":"detected","name":"Netflix","amountMinor":2000,"day":20,"logo":"netflix"}]}"#
            try? MoneyboardMonthliesSync.apply(to: &user)
            let previous = PaymentDates.calendar.date(byAdding: .month, value: -1, to: Date())!
            let period = String(PaymentDates.isoString(previous).prefix(7))
            user.moneyboardStatements = [.init(bank: "Synthetic Bank", card: "0000", close: period + "-28", rows: [
                .init(date: period + "-01", name: "Rent", amount: 200000, cat: "Housing", isMonthly: true),
                .init(date: period + "-15", name: "Tesla Car Payment", amount: 98000, cat: "Transport", isMonthly: true),
                .init(date: period + "-20", name: "Netflix", amount: 2000, cat: "Leisure", isMonthly: true),
                .init(date: period + "-12", name: "SYNTHETIC CAFE", amount: 20000, cat: "Dining", isMonthly: false),
                .init(date: period + "-18", name: "SYNTHETIC SHOP", amount: 30000, cat: "Shopping", isMonthly: false)])]
            if ProcessInfo.processInfo.arguments.contains("--thrifty-daily-history-fixtures") {
                let start = PaymentDates.isoDate(period + "-01")!
                user.months.append(Month(budget: 1000, purchases: [
                    Purchase(name: "SYNTHETIC TRACKED FALLBACK", date: PaymentDates.isoDate(period + "-22")!, cost: 35, category: "Dining"),
                    Purchase(name: "SYNTHETIC REPLACED", date: PaymentDates.isoDate(period + "-12")!, cost: 200, category: "Dining"),
                    Purchase(name: "SYNTHETIC BILL DAY", date: start, cost: 90, category: "Dining")],
                    startDate: start, endDate: PaymentDates.isoDate(period + "-28")!))
            }
        }
        return user
    }

    var body: some View {
        TabView(selection: $demoSelection) {
            MonthlyView(month: $manager.currentUser.months[0])
                .id(demoTabGeneration[1, default: 0])
                .tabItem { Label("Home", systemImage: "house") }.tag(1)
            if !isReadmeFixture {
                NavigationStack { CategorySettingsView() }
                    .id(demoTabGeneration[2, default: 0])
                    .tabItem { Label("Categories", systemImage: "tag") }.tag(2)
            }
            HistoryView(months: $manager.currentUser.months)
                .id(demoTabGeneration[3, default: 0])
                .tabItem { Label("History", systemImage: "clock") }.tag(3)
            NavigationStack {
                List {
                    if isReadmeFixture {
                        SettingsLink(name: "Categories", icon: "tag", destination: CategorySettingsView())
                    }
                    SettingsLink(name: "Budget", icon: "creditcard.and.123", destination: BudgetSetting(budget: $manager.currentUser.budget))
                        .accessibilityIdentifier("settings.budget")
                    if ProcessInfo.processInfo.arguments.contains("--thrifty-budget-sync-fixtures") {
                        Button("Apply synthetic Moneyboard budget") { manager.currentUser.setMonthlyBudget(1000) }
                            .accessibilityIdentifier("demo.syncBudget")
                    }
                    SettingsLink(name: "Payments", icon: "calendar.badge.clock", destination: PaymentsView())
                        .accessibilityIdentifier("settings.payments")
                    BankPurchaseSettingsLinks()
                    SettingsLink(name: "Night Mode", icon: "moon.stars", destination: TestView())
                    SettingsLink(name: "Purchase style", icon: "list.bullet.rectangle", destination: AnyView(PurchaseStyleSettingsView()))
                        .accessibilityIdentifier("settings.purchaseStyle")
                }.navigationTitle("Settings")
            }
            .id(demoTabGeneration[4, default: 0])
            .tabItem { Label("Settings", systemImage: "gear") }.tag(4)
        }
        .environmentObject(manager)
        .onChange(of: demoSelection) { demoTabGeneration[$0, default: 0] += 1 }
        .environment(\.openURL, OpenURLAction { url in
            guard isBankFixture else { return .systemAction }
            lastSetupURL = url.absoluteString
            return .handled
        })
        .onAppear {
            if isBankFixture && !preparedBankFixture {
                preparedBankFixture = true
                try? BankCaptureStore.shared.configure(for: manager.currentUser, enabled: false)
            }
        }
        .safeAreaInset(edge: .top) {
            if !isReadmeFixture {
                VStack(spacing: 2) {
                    Text("Demo · changes stay on this device").font(.caption)
                    if isBankFixture && !lastSetupURL.isEmpty {
                        Text(lastSetupURL).font(.caption2).accessibilityIdentifier("demo.openedSetupURL")
                    }
                }
                .frame(maxWidth: .infinity).padding(6)
                .background(Theme.pcream.mainColor).foregroundColor(.black)
            }
        }
    }
}
