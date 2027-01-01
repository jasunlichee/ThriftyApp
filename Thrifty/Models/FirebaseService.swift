//
//  FirebaseService.swift
//  Thrifty
//
//  Created by Jason Li on 9/21/24.
//

import Foundation
import Firebase
import FirebaseFirestoreInternal
import FirebaseFirestore
import FirebaseAuth
import FirebaseCore
import GoogleSignIn
import AuthenticationServices
import CryptoKit

@MainActor
class FirebaseService: ObservableObject {
    @Published var currentUser: ThriftyUser = ThriftyUser.sampleUser {
        didSet {
            if oldValue.id != currentUser.id { historyProjection = nil }
            scheduleWidgetUpdate()
        }
    }
    @Published var loggedIn: Bool = false {
        didSet {
            if !loggedIn { historyProjection = nil }
            if loggedIn { scheduleWidgetUpdate() }
            else if !isLocalPreview {
                widgetPublishTask?.cancel()
                WidgetBudgetPublisher.signOut()
            }
        }
    }
    @Published var isLoading: Bool = true {
        didSet { if !isLoading { scheduleWidgetUpdate() } }
    }
    @Published var loadError: String?
    @Published var saveError: String?
    @Published var bankCaptureError: String?
    private(set) var isLocalPreview = false
    private var categoryListener: ListenerRegistration?
    private var statementDecodingTask: Task<[MoneyboardStatement], Error>?
    private var statementLoadGeneration = 0
    private var statementListener: ListenerRegistration?
    @Published var statementSyncError: String?
    @Published var paymentSyncError: String?
    // Survives tab-root resets; never shared across account switches.
    var historyProjection: HistoryProjection?
    private var isImportingBankPurchases = false
    private let captureStore: BankCaptureStore
    private var widgetPublishTask: Task<Void, Never>?
        
    init(previewUser: ThriftyUser? = nil, captureStore: BankCaptureStore = .shared) {
        self.captureStore = captureStore
        if let user = previewUser {
            isLocalPreview = true
            currentUser = user
            currentUser.ensureCurrentMonth()
            loggedIn = true
            isLoading = false
        } else {
            checkAuthenticationStatus()
        }
    }

    var canAccessNotificationTestTools: Bool {
        guard loggedIn else { return false }
        if isLocalPreview { return NotificationTestAccess.allows(authenticatedEmail: currentUser.email) }
        guard let user = Auth.auth().currentUser, user.uid == currentUser.id else { return false }
        return NotificationTestAccess.allows(authenticatedEmail: user.email)
    }

    func checkAuthenticationStatus() {
        isLoading = true
        if let userID = Auth.auth().currentUser?.uid {
            if let snapshot = try? WidgetBudgetStore.shared.read(), snapshot.ownerID != userID {
                WidgetBudgetPublisher.signOut()
            }
            loadUserData(userID: userID)
            print("Pulled data")
        } else {
            print("Not logged in")
            loggedIn = false
            isLoading = false
        }
    }

    func loadUserData(userID: String) {
        guard !isLocalPreview else { return }
        isLoading = true
        loadError = nil
        Firestore.firestore().collection("users").document(userID).getDocument { document, error in
            Task { @MainActor in
                guard Auth.auth().currentUser?.uid == userID else {
                    self.isLoading = false
                    self.loggedIn = false
                    return
                }
                guard error == nil, let document = document else {
                    self.loadError = "Your account could not be loaded. Check your connection and try again."
                    self.isLoading = false
                    return
                }
                if document.exists {
                    do {
                        let user = try document.data(as: ThriftyUser.self)
                        guard user.id == userID else { throw CocoaError(.coderReadCorrupt) }
                        self.currentUser = user
                        self.listenForStatements(userID: userID)
                        let migratedPayments = self.currentUser.migrateLegacyPayments()
                        let syncedPayments = self.refreshMoneyboardMonthlies()
                        let changed = self.currentUser.ensureCurrentMonth() || migratedPayments || syncedPayments
                        self.loggedIn = true
                        self.isLoading = false
                        self.refreshBankCaptureProfile()
                        if changed { self.saveData() }
                        self.importCapturedBankPurchases()
                        NotificationsManager.shared.schedulePaymentReminders(for: self.currentUser)
                    } catch {
                        self.loadError = "Your saved account could not be read. Your data has not been replaced."
                        self.isLoading = false
                    }
                } else if document.metadata.isFromCache {
                    self.loadError = "Connect to the internet to load your account."
                    self.isLoading = false
                } else {
                    self.createNewUserData(userID: userID, email: Auth.auth().currentUser?.email ?? "", billingCycle: Date())
                    self.loggedIn = true
                    self.isLoading = false
                }
            }
        }
    }

    func reauthenticateWithEmailPassword(email: String, password: String) async throws {
        guard let user = Auth.auth().currentUser else {
            throw NSError(domain: "FirebaseAuthError", code: -1, userInfo: [NSLocalizedDescriptionKey: "No authenticated user found."])
        }
        
        let credential = EmailAuthProvider.credential(withEmail: email, password: password)
        

        try await user.reauthenticate(with: credential)
        print("Reauthentication successful with email/password.")
    }

    
    func reauthenticateWithGoogle() async throws{
        guard let clientID = FirebaseApp.app()?.options.clientID else { return }
        
        guard let user = Auth.auth().currentUser else {
            throw NSError(domain: "FirebaseAuthError", code: -1, userInfo: [NSLocalizedDescriptionKey: "No authenticated user found."])
        }
        
        let previousEmail = currentUser.email
        
        let config = GIDConfiguration(clientID: clientID)
        GIDSignIn.sharedInstance.configuration = config
        
        
        let userAuth = try await GIDSignIn.sharedInstance.signIn(withPresenting: ApplicationUtility.rootViewController)
        
        let googleUser = userAuth.user
        
        guard let idToken = googleUser.idToken?.tokenString,
            let googleEmail = googleUser.profile?.email else {
            throw NSError(domain: "GoogleSignInError", code: -1, userInfo: [NSLocalizedDescriptionKey: "Failed to retrieve Google user information"])
        }
        
        if googleEmail != previousEmail {
            throw NSError(domain: "GoogleSignInError", code: -1, userInfo: [NSLocalizedDescriptionKey: "The account you selected does not match the currently logged-in user."])
        }
        
        let accessToken = googleUser.accessToken.tokenString
        let credential = GoogleAuthProvider.credential(withIDToken: idToken, accessToken: accessToken)
        
        
        try await user.reauthenticate(with: credential)
    }
    
    func signInWithGoogle() async throws {
        guard let clientID = FirebaseApp.app()?.options.clientID else { return }
        
        let config = GIDConfiguration(clientID: clientID)
        GIDSignIn.sharedInstance.configuration = config
        
        let userAuth = try await GIDSignIn.sharedInstance.signIn(withPresenting: ApplicationUtility.rootViewController)
        
        let googleUser = userAuth.user
        
        guard let idToken = googleUser.idToken?.tokenString
            else {
            throw NSError(domain: "GoogleSignInError", code: -1, userInfo: [NSLocalizedDescriptionKey: "Failed to retrieve Google user information"])
        }
        
        let accessToken = googleUser.accessToken
        
        let credential = GoogleAuthProvider.credential(withIDToken: idToken, accessToken: accessToken.tokenString)
        
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            Auth.auth().signIn(with: credential) { authResult, error in
                if let error = error {
                    continuation.resume(throwing: error) // Resumes with the error if it occurs
                } else {
                    continuation.resume() // Resumes successfully when sign-in is successful
                }
            }
        }
        
    }
    
    func signOutWithGoogle() {
        do {
            try captureStore.pauseCapture()
            try Auth.auth().signOut()
            GIDSignIn.sharedInstance.signOut()
            NotificationsManager.shared.removePaymentReminders()
            PaymentNavigation.shared.showPayments = false
            BankPurchaseNavigation.shared.destination = nil
            currentUser = .sampleUser
            self.loggedIn = false
        } catch let signOutError as NSError {
            print("Error signing out: \(signOutError.localizedDescription)")
        }
    }
    
    func deleteData() async throws {
        try captureStore.pauseCapture()
        let db = Firestore.firestore()
        let userRef = db.collection("users").document(currentUser.id)
        
        try await userRef.delete()
    }
    
    func deleteAccount() async throws {
        guard let user = Auth.auth().currentUser else {
            throw URLError(.badURL)
        }
        
        let ownerID = user.uid
        try await user.delete()
        try captureStore.removeAccountData(ownerID)
        NotificationsManager.shared.removePaymentReminders()
        PaymentNavigation.shared.showPayments = false
        BankPurchaseNavigation.shared.destination = nil
        currentUser = .sampleUser
        loggedIn = false
    }
    
    func logOut() throws {
        statementListener?.remove(); statementListener = nil
        categoryListener?.remove(); categoryListener = nil
        statementSyncError = nil
        try captureStore.pauseCapture()
        try AuthenticationManager.shared.signOut()
        NotificationsManager.shared.removePaymentReminders()
        PaymentNavigation.shared.showPayments = false
        BankPurchaseNavigation.shared.destination = nil
        currentUser = .sampleUser
        loggedIn = false
        loadError = nil
        saveError = nil
    }

    func createNewUserData(userID: String, email: String, billingCycle: Date) {
        let calendar = Calendar.current
        let currentDate = Date()

        var startComponents = calendar.dateComponents([.year, .month], from: currentDate)
        startComponents.day = 1
        let startDate = calendar.date(from: startComponents)!
        let range = calendar.range(of: .day, in: .month, for: currentDate)!
        let lastDay = range.count
        var endComponents = calendar.dateComponents([.year, .month], from: currentDate)
        endComponents.day = lastDay
        let endDate = calendar.date(from: endComponents)!
        let newMonth = Month(budget: 1000.0, purchases: [], startDate: startDate, endDate: endDate)
        
        self.currentUser = ThriftyUser(id: userID, email: email, billingCycle: startDate, months: [newMonth], budget: 1000.0)
        saveUserData(user: currentUser)
    }
    
    func saveData(completion: ((Bool) -> Void)? = nil) {
        currentUser.ensureCurrentMonth()
        guard !isLocalPreview else { completion?(true); return }
        refreshBankCaptureProfile()
        saveUserData(user: currentUser, completion: completion)
        NotificationsManager.shared.schedulePaymentReminders(for: currentUser)
    }

    func saveUserData(user: ThriftyUser, completion: ((Bool) -> Void)? = nil) {
        guard !isLocalPreview else { completion?(true); return }
        guard Auth.auth().currentUser?.uid == user.id else {
            saveError = "Sign in again before saving changes."
            completion?(false)
            return
        }
        do {
            var storedUser = user
            storedUser.categoryAppearances = Dictionary(uniqueKeysWithValues: user.categories.map { ($0, user.categoryAppearance(for: $0)) })
            storedUser.moneyboardStatements = nil
            // Desktop-owned fields must not be overwritten by a stale phone snapshot.
            storedUser.moneyboardRulesJSON = nil
            storedUser.moneyboardBillIDs = nil
            storedUser.moneyboardMonthliesJSON = nil
            try Firestore.firestore().collection("users").document(user.id).setData(from: storedUser, merge: true) { error in
                Task { @MainActor in
                    self.saveError = error == nil ? nil : "Changes have not synced. Check your connection and try again."
                    completion?(error == nil)
                }
            }
        } catch {
            saveError = "Changes could not be saved. Please try again."
            completion?(false)
        }
    }

    func refreshBankCaptureProfile() {
        guard !isLocalPreview else { return }
        do { try captureStore.configure(for: currentUser); bankCaptureError = nil }
        catch { bankCaptureError = BankCaptureStore.StoreError.unavailable.localizedDescription }
    }

    func importCapturedBankPurchases() {
        guard !isLocalPreview, loggedIn, !isLoading,
              Auth.auth().currentUser?.uid == currentUser.id else { return }
        do {
            let state = try captureStore.snapshot()
            let entries = state.entries.filter { $0.ownerID == currentUser.id && !$0.imported }
            guard !entries.isEmpty else { return }
            currentUser.importBankPurchases(entries)
            currentUser.ensureCurrentMonth()
            guard !isImportingBankPurchases else { return }
            isImportingBankPurchases = true
            let ownerID = currentUser.id
            let ids = Set(entries.map(\.id))
            // Retain the local queue until Firestore confirms the write. Retried UUIDs are idempotent.
            saveData { success in
                self.isImportingBankPurchases = false
                if success {
                    do {
                        try self.captureStore.acknowledge(ids, ownerID: ownerID)
                        NotificationCenter.default.post(name: .bankCaptureStateChanged, object: nil)
                        self.importCapturedBankPurchases()
                    }
                    catch { self.bankCaptureError = BankCaptureStore.StoreError.unavailable.localizedDescription }
                }
            }
        } catch { bankCaptureError = BankCaptureStore.StoreError.unavailable.localizedDescription }
    }

    private func listenForStatements(userID: String) {
        statementLoadGeneration += 1
        statementListener?.remove()
        categoryListener?.remove()
        categoryListener = Firestore.firestore().collection("users").document(userID).addSnapshotListener { snapshot, error in
            Task { @MainActor in
                guard error == nil, let snapshot = snapshot, !snapshot.metadata.hasPendingWrites,
                      self.currentUser.id == userID, Auth.auth().currentUser?.uid == userID,
                      let user = try? snapshot.data(as: ThriftyUser.self) else { return }
                if self.currentUser.customCategories == user.customCategories,
                   self.currentUser.removedCategories == user.removedCategories,
                   self.currentUser.categoryAppearances == user.categoryAppearances,
                   self.currentUser.moneyboardRulesJSON == user.moneyboardRulesJSON,
                   self.currentUser.moneyboardBillIDs == user.moneyboardBillIDs,
                   self.currentUser.moneyboardMonthliesJSON == user.moneyboardMonthliesJSON,
                   self.currentUser.moneyboardDismissedPayments == user.moneyboardDismissedPayments,
                   self.currentUser.payments == user.payments,
                   self.currentUser.budget == user.budget,
                   self.currentUser.months.first(where: {
                       Calendar.current.isDate($0.startDate, equalTo: Date(), toGranularity: .month)
                   })?.budget == user.budget { return }
                self.currentUser.customCategories = user.customCategories
                self.currentUser.removedCategories = user.removedCategories
                self.currentUser.categoryAppearances = user.categoryAppearances
                for (category, appearance) in user.categoryAppearances ?? [:] {
                    self.currentUser.setCategoryAppearance(appearance, for: category)
                }
                self.currentUser.moneyboardRulesJSON = user.moneyboardRulesJSON
                self.currentUser.moneyboardBillIDs = user.moneyboardBillIDs
                self.currentUser.moneyboardMonthliesJSON = user.moneyboardMonthliesJSON
                self.currentUser.moneyboardDismissedPayments = user.moneyboardDismissedPayments
                self.currentUser.payments = user.payments
                self.currentUser.setMonthlyBudget(user.budget)
                self.refreshBankCaptureProfile()
                if self.refreshMoneyboardMonthlies() { self.saveData() }
                else { NotificationsManager.shared.schedulePaymentReminders(for: self.currentUser) }
            }
        }
        statementListener = Firestore.firestore().collection("users").document(userID).collection("statements")
            .addSnapshotListener { snapshot, error in
                Task { @MainActor in
                    guard Auth.auth().currentUser?.uid == userID, self.currentUser.id == userID else { return }
                    guard error == nil, let snapshot = snapshot else {
                        self.statementSyncError = "Statement sync is unavailable. Tracked history is still available."
                        return
                    }
                    self.statementLoadGeneration += 1
                    let generation = self.statementLoadGeneration
                    do {
                        let payloads = try snapshot.documents.map { document -> String in
                            guard let payload = document.data()["payload"] as? String, payload.utf8.count <= 900_000 else {
                                throw CocoaError(.coderReadCorrupt)
                            }
                            return payload
                        }
                        self.statementDecodingTask?.cancel()
                        let decoder = Task.detached(priority: .utility) {
                            try Self.decodeStatementPayloads(payloads)
                        }
                        self.statementDecodingTask = decoder
                        let values = try await decoder.value
                        guard self.statementLoadGeneration == generation,
                              Auth.auth().currentUser?.uid == userID, self.currentUser.id == userID else { return }
                        if self.currentUser.moneyboardStatements != values { self.currentUser.moneyboardStatements = values }
                        self.statementSyncError = nil
                    } catch {
                        guard self.statementLoadGeneration == generation else { return }
                        self.statementSyncError = "A statement could not be read. Existing history has been kept."
                    }
                }
            }
    }

    private nonisolated static func decodeStatementPayloads(_ payloads: [String]) throws -> [MoneyboardStatement] {
        try payloads.map { payload in
            try Task.checkCancellation()
            let statement = try JSONDecoder().decode(MoneyboardStatement.self, from: Data(payload.utf8))
            guard statement.isValid else { throw CocoaError(.coderReadCorrupt) }
            return statement
        }
    }

    /// Explicit pull-to-refresh; ordinary History visits reuse the local projection.
    func refreshStatementHistory() async {
        guard loggedIn, !isLocalPreview else { return }
        let userID = currentUser.id
        guard Auth.auth().currentUser?.uid == userID else { return }
        statementLoadGeneration += 1
        let generation = statementLoadGeneration
        do {
            let snapshot = try await Firestore.firestore().collection("users").document(userID)
                .collection("statements").getDocuments(source: .server)
            guard loggedIn, currentUser.id == userID, Auth.auth().currentUser?.uid == userID else { return }
            // If the live listener received newer data during the request, let it win.
            guard statementLoadGeneration == generation else {
                if let decoding = statementDecodingTask { _ = try? await decoding.value }
                return
            }
            let payloads = try snapshot.documents.map { document -> String in
                guard let payload = document.data()["payload"] as? String, payload.utf8.count <= 900_000 else {
                    throw CocoaError(.coderReadCorrupt)
                }
                return payload
            }
            statementDecodingTask?.cancel()
            let decoder = Task.detached(priority: .utility) {
                try Self.decodeStatementPayloads(payloads)
            }
            statementDecodingTask = decoder
            let values = try await decoder.value
            guard !Task.isCancelled, statementLoadGeneration == generation,
                  currentUser.id == userID, Auth.auth().currentUser?.uid == userID else { return }
            if currentUser.moneyboardStatements != values { currentUser.moneyboardStatements = values }
            statementSyncError = nil
        } catch {
            guard !Task.isCancelled, statementLoadGeneration == generation,
                  currentUser.id == userID, Auth.auth().currentUser?.uid == userID else { return }
            statementSyncError = "History could not be refreshed. Saved history is still available."
        }
    }

    private func refreshMoneyboardMonthlies() -> Bool {
        do {
            let changed = try MoneyboardMonthliesSync.apply(to: &currentUser)
            paymentSyncError = nil
            return changed
        } catch {
            paymentSyncError = "Moneyboard monthlies could not be read. Existing payments have been kept."
            return false
        }
    }

    func refreshForActiveScene() {
        guard loggedIn, !isLocalPreview else { return }
        if currentUser.ensureCurrentMonth() { saveData() }
        importCapturedBankPurchases()
        NotificationsManager.shared.schedulePaymentReminders(for: currentUser)
        scheduleWidgetUpdate()
    }

    private func scheduleWidgetUpdate() {
        widgetPublishTask?.cancel()
        guard !isLocalPreview, loggedIn, !isLoading,
              Auth.auth().currentUser?.uid == currentUser.id else { return }
        widgetPublishTask = Task { @MainActor [weak self] in
            do { try await Task.sleep(nanoseconds: 150_000_000) } catch { return }
            guard let self, !Task.isCancelled, self.loggedIn, !self.isLoading,
                  Auth.auth().currentUser?.uid == self.currentUser.id else { return }
            WidgetBudgetPublisher.publish(user: self.currentUser, captureStore: self.captureStore)
        }
    }

    func saveMonthToFirestore(userID: String, month: Month) {
        currentUser.months.insert(month, at: 0)
        saveData()
    }
    
    func addCurrentMonth(userID: String) {
        let calendar = Calendar.current
        let currentDate = Date()

        var startComponents = calendar.dateComponents([.year, .month], from: currentDate)
        startComponents.day = 1
        let startDate = calendar.date(from: startComponents)!
        let range = calendar.range(of: .day, in: .month, for: currentDate)!
        let lastDay = range.count
        var endComponents = calendar.dateComponents([.year, .month], from: currentDate)
        endComponents.day = lastDay
        let endDate = calendar.date(from: endComponents)!
        let newMonth = Month(budget: currentUser.budget, purchases: [], startDate: startDate, endDate: endDate)
        
        print(userID)
        print("Adding current month")
        saveMonthToFirestore(userID: userID, month: newMonth)
    }
    
    func isSameMonthAndYear(as inputDate: Date) -> Bool {
        let calendar = Calendar.current
        let today = Date()
        let currentComponents = calendar.dateComponents([.year, .month], from: today)
        let givenComponents = calendar.dateComponents([.year, .month], from: inputDate)

        return currentComponents.year == givenComponents.year && currentComponents.month == givenComponents.month
    }
    
}
