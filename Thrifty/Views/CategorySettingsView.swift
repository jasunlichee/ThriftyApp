import SwiftUI
import UIKit

struct CategorySettingsView: View {
    @EnvironmentObject private var manager: FirebaseService
    @State private var categoryToDelete: String?
    @State private var showDeleteConfirmation = false

    var body: some View {
        List {
            Section {
                NavigationLink(destination: CategoryEditorView()) {
                    Label("Add category", systemImage: "plus.circle")
                }
            }
            Section(footer: Text("Tap a category to change its name, icon, or color. Deleting it moves its purchases to Uncategorized.")) {
                ForEach(manager.currentUser.categories, id: \.self) { category in
                    let style = manager.currentUser.categoryAppearance(for: category)
                    NavigationLink(destination: CategoryEditorView(category: category)) {
                        HStack(spacing: 12) {
                            Image(systemName: style.icon)
                                .resizable().scaledToFit()
                                .frame(width: 24, height: 24)
                                .frame(width: 44, height: 44)
                                .foregroundColor(style.foregroundColor)
                                .background(style.color, in: RoundedRectangle(cornerRadius: 8))
                            Text(category)
                            Spacer()
                        }
                        .padding(.vertical, 3)
                        .contentShape(Rectangle())
                    }
                    .swipeActions {
                        if category != "Uncategorized" {
                            Button("Delete", role: .destructive) {
                                categoryToDelete = category
                                showDeleteConfirmation = true
                            }
                        }
                    }
                }
            }
        }
        .navigationTitle("Categories")
        .confirmationDialog("Delete \(categoryToDelete ?? "category")? Its purchases will move to Uncategorized.",
                            isPresented: $showDeleteConfirmation,
                            titleVisibility: .visible) {
            Button("Delete category", role: .destructive) {
                if let name = categoryToDelete {
                    manager.currentUser.removeCategory(name)
                    manager.saveData()
                }
                categoryToDelete = nil
            }
            Button("Cancel", role: .cancel) { categoryToDelete = nil }
        }
    }
}

private struct CategoryEditorView: View {
    var category: String? = nil
    @EnvironmentObject private var manager: FirebaseService
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var appearance = CategoryAppearance(icon: "tag", theme: .porange)
    @State private var invalidName = false
    @State private var initialized = false
    @State private var recentColors: [String] = []
    private var recentColorKey: String { "category.recentColors." + manager.currentUser.id }

    private func swatch(_ hex: String) -> some View {
        let value = CategoryAppearance(icon: "tag", theme: .porange, isCustom: true, colorHex: hex)
        return Circle().fill(value.color)
            .frame(width: 30, height: 30)
            .overlay(Circle().stroke(Color.primary.opacity(0.15), lineWidth: 1))
            .padding(5)
            .overlay(Circle().stroke(appearance.hex == hex ? Color.accentColor : .clear, lineWidth: 2))
            .frame(width: 44, height: 44)
            .contentShape(Rectangle())
    }

    private func rememberColor() {
        let hex = appearance.hex
        recentColors = Array(([hex] + recentColors.filter { $0 != hex }).prefix(10))
        UserDefaults.standard.set(recentColors, forKey: recentColorKey)
    }

    var body: some View {
        Form {
            Section("Name") {
                TextField("Category name", text: $name).disabled(category == "Uncategorized")
                    .accessibilityIdentifier("category.name")
                if invalidName {
                    Text("Choose a unique name of 1–40 characters. ‘All’ is reserved for filtering.").foregroundColor(.red)
                }
            }
            Section {
                CategoryPurchasePreview(name: name, appearance: appearance)
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets(top: 0, leading: 0, bottom: 0, trailing: 0))
            } header: {
                Text("Purchase preview")
            } footer: {
                Text("Test purchase only. It is not added to your spending.")
            }
            Section("Icon") {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 5), spacing: 12) {
                    ForEach(CategoryAppearance.icons, id: \.self) { icon in
                        Button { appearance.icon = icon } label: {
                            Image(systemName: icon).resizable().scaledToFit()
                                .frame(width: 24, height: 24)
                                .frame(width: 44, height: 44)
                                .contentShape(Rectangle())
                                .background(appearance.icon == icon ? Color.accentColor.opacity(0.2) : .clear,
                                            in: RoundedRectangle(cornerRadius: 8))
                        }
                        .buttonStyle(.borderless)
                        .accessibilityLabel(icon.replacingOccurrences(of: ".", with: " "))
                        .accessibilityAddTraits(appearance.icon == icon ? .isSelected : [])
                    }
                }
            }
            Section("Color") {
                ColorPicker("Category color", selection: Binding(
                    get: { appearance.color },
                    set: { color in
                        guard let space = CGColorSpace(name: CGColorSpace.sRGB),
                              let converted = UIColor(color).cgColor.converted(to: space, intent: .defaultIntent, options: nil),
                              let values = converted.components, values.count >= 3 else { return }
                        let rgb = values.prefix(3).map { Int((min(1, max(0, $0)) * 255).rounded()) }
                        appearance.colorHex = String(format: "#%02X%02X%02X", rgb[0], rgb[1], rgb[2])
                        appearance.isCustom = true
                    }), supportsOpacity: false)
                    .accessibilityIdentifier("category.color")
                Text("Tap the swatch, then choose Spectrum or Sliders for a continuous color scale.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            if !recentColors.isEmpty {
                Section("Recent colors") {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 44), spacing: 8)], spacing: 8) {
                        ForEach(recentColors, id: \.self) { hex in
                            Button {
                                appearance.colorHex = hex
                                appearance.isCustom = true
                            } label: { swatch(hex) }
                            .buttonStyle(.plain)
                            .accessibilityLabel("Recent color " + hex)
                            .accessibilityAddTraits(appearance.hex == hex ? .isSelected : [])
                        }
                    }
                }
            }
            Section("Preset colors") {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 44), spacing: 8)], spacing: 8) {
                    ForEach(Theme.allCases) { theme in
                        Button {
                            appearance.theme = theme
                            appearance.colorHex = theme.hex
                            appearance.isCustom = true
                        } label: { swatch(theme.hex) }
                        .buttonStyle(.plain)
                        .accessibilityLabel(theme.name)
                        .accessibilityIdentifier("category.preset." + theme.rawValue)
                        .accessibilityAddTraits(appearance.hex == theme.hex ? .isSelected : [])
                    }
                }
            }
        }
        .navigationTitle(category == nil ? "New category" : "Edit category")
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("Save") {
                    appearance.isCustom = true
                    let saved: Bool
                    if let category = category {
                        saved = manager.currentUser.updateCategory(category, name: name, appearance: appearance)
                    } else {
                        saved = manager.currentUser.addCategory(name, appearance: appearance)
                    }
                    invalidName = !saved
                    if saved { rememberColor(); manager.saveData(); dismiss() }
                }.accessibilityIdentifier("category.save")
            }
        }
        .onAppear {
            guard !initialized else { return }
            initialized = true
            var seen = Set<String>()
            recentColors = (UserDefaults.standard.stringArray(forKey: recentColorKey) ?? []).compactMap(CategoryAppearance.validHex).filter { seen.insert($0).inserted }
            if let category = category {
                name = category
                appearance = manager.currentUser.categoryAppearance(for: category)
            }
        }
    }
}

/// Presentation only: never inserted into the user's purchases or saved to a service.
struct CategoryPurchasePreview: View {
    let name: String
    let appearance: CategoryAppearance
    @AppStorage(PurchaseListStyle.storageKey) private var storedStyle = PurchaseListStyle.iconTiles.rawValue
    private static let sampleID = UUID(uuidString: "00000000-0000-0000-0000-000000000001")!

    var body: some View {
        let style = PurchaseListStyle.resolved(storedStyle)
        let category = name.trimmingCharacters(in: .whitespacesAndNewlines)
        PurchaseCardContent(
            purchase: Purchase(id: Self.sampleID, name: "Sample purchase", date: Date(), cost: 12.34,
                               category: category.isEmpty ? "New category" : category),
            appearance: appearance, style: style, showsChevron: true)
            .accessibilityIdentifier("category.purchasePreview." + style.rawValue)
            .allowsHitTesting(false)
    }
}
