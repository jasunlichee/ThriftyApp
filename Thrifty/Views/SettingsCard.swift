//
//  SettingsCard.swift
//  Thrifty
//
//  Created by Jason Li on 11/6/24.
//

import SwiftUI

struct SettingsCard: View {
    @Environment(\.colorScheme) private var scheme
    var name: String
    var bg: Color
    var icon: String
    var body: some View {
        HStack{
            Image(systemName: icon)
                .resizable()
                .scaledToFit()
                .frame(width: 30, height: 30)
            Text("\(name)")
                .font(.headline)
                .padding()
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding()
        .frame(maxWidth: .infinity, maxHeight: 60)
        .background(scheme == .dark ? Theme.settingsSurface(dark: true) : bg)
        .foregroundStyle(scheme == .dark ? Color.white : Color.black)
        .cornerRadius(10)
        .contentShape(Rectangle())
    }
}

#Preview {
    SettingsCard(name: "Account", bg: Theme.seafoam.mainColor, icon: "person.circle")
}

struct SettingsLink<Destination: View>: View {
    @Environment(\.colorScheme) private var scheme
    let name: String
    let icon: String
    let destination: Destination
    var body: some View {
        NavigationLink(destination: destination) {
            SettingsCard(name: name, bg: Theme.seafoam.mainColor, icon: icon)
        }
        .foregroundColor(scheme == .dark ? .white : .black)
        .listRowBackground(Theme.settingsSurface(dark: scheme == .dark))
        .listRowInsets(EdgeInsets(top: 0, leading: 5, bottom: 0, trailing: 15))
    }
}
