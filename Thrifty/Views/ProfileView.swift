//
//  ProfileView.swift
//  Thrifty
//
//  Created by Jason Li on 9/12/24.
//

import SwiftUI
import Firebase
import GoogleSignIn
import FirebaseAuth

struct ProfileView: View {
    @Binding var loggedIn: Bool
    @Binding var billingCycle: Date
    @Binding var isLoading: Bool
    @EnvironmentObject var googleVM: GoogleVM
    @EnvironmentObject var appleVM: AppleVM
    @StateObject var vm = ProfileVM()
    @EnvironmentObject var firestoreManager: FirebaseService
    
    @State private var signOutFailed = false
    var bg: Color = Theme.seafoam.mainColor
    
    var body: some View {
        NavigationStack {
            VStack {
                List {
                    Section("Account Settings") {
                        SettingsLink(name: "Profile", icon: "person.circle", destination: ProfileSetting(isLoading: $isLoading))
                        SettingsLink(name: "Payments", icon: "calendar.badge.clock", destination: PaymentsView())
                        SettingsLink(name: "Budget", icon: "creditcard.and.123", destination: BudgetSetting(budget: $firestoreManager.currentUser.budget))
                    }
                    Section("App Settings") {
                        SettingsLink(name: "Categories", icon: "tag", destination: CategorySettingsView())
                        BankPurchaseSettingsLinks()
                        SettingsLink(name: "Notifications", icon: "bell.badge", destination: NotificationSetting())
                        SettingsLink(name: "Night Mode", icon: "moon.stars", destination: TestView())
                        SettingsLink(name: "Purchase style", icon: "list.bullet.rectangle", destination: AnyView(PurchaseStyleSettingsView()))
                            .accessibilityIdentifier("settings.purchaseStyle")
                        SettingsLink(name: "Acknowledgments", icon: "info.circle", destination:
                            ScrollView { Text(MoneyboardClassifier.license).padding() }.navigationTitle("Acknowledgments"))
                    }


                }
                .navigationTitle("Profile Settings")
                .scrollContentBackground(.hidden)
                .toolbar{
                    ToolbarItem(placement: .topBarTrailing){
                        Button("Sign Out", role: .destructive, action: signOut)
                            .accessibilityIdentifier("profile.signOut")
                    }
                }
                
                
            }
            .onAppear { try? vm.loadCurrentUser() }
            .alert("Could not sign out", isPresented: $signOutFailed) {
                Button("OK", role: .cancel) {}
            } message: {
                Text("Bank capture could not be paused or the session could not be closed. Please try again.")
            }
        }
        
        
    }
    private func signOut() {
        do {
            try firestoreManager.logOut()
            googleVM.signOut()
            loggedIn = false
            isLoading = true
        } catch { signOutFailed = true }
    }

}

struct ProfileView_Previews: PreviewProvider {
    static var previews: some View {
        let gPreview = GoogleVM()
        let firePreview = FirebaseService()
        ProfileView(loggedIn: .constant(false), billingCycle: .constant(Date()), isLoading:.constant(true)).environmentObject(gPreview).environmentObject(firePreview)
    }
}
