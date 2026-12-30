import SwiftUI

struct TestView: View {
    @AppStorage("thrifty.nightMode") private var nightMode = false
    var body: some View {
        Form {
            Toggle("Night Mode", isOn: $nightMode)
                .accessibilityIdentifier("settings.nightMode")
        }
        .navigationTitle("Night Mode")
    }
}
