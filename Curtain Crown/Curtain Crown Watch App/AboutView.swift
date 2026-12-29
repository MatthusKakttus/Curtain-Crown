//
//  AboutView.swift
//  Curtain Crown Watch App
//
//  Who made the app, what it does with data, and the license of pySwitchbot.
//

import SwiftUI

struct AboutView: View {
    private static let website = "matthuskakttus.github.io/Curtain-Crown"

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                section("Curtain Crown \(version)") {
                    Text("Controls the SwitchBot Curtain 3 over Bluetooth.")
                    Text(
                        "An independent app. It is not made by, affiliated with or endorsed by SwitchBot."
                    )
                }
                section("Privacy") {
                    Text(
                        "Curtain Crown collects no data and never uses the internet. Bluetooth is only used to find and control your curtains."
                    )
                    Text(
                        "The speed you choose is stored on this watch until you delete the app. Delays and schedules are stored in the curtain until you remove them."
                    )
                    Text(
                        "Apple may give the developer crash reports if you share analytics, and your feedback if you use TestFlight."
                    )
                    Text("Full policy: \(Self.website)/privacy.html")
                }
                section("Help") {
                    Text(verbatim: "\(Self.website)/support.html")
                }
                section("License") {
                    Text("Based on pySwitchbot, with notes from ha-switchbot-ble.")
                    Text(verbatim: Self.license)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .scenePadding(.horizontal)
        }
        .navigationTitle("About")
    }

    private var version: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""
    }

    private func section(
        _ title: LocalizedStringKey, @ViewBuilder content: () -> some View
    ) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.headline)
            Group(content: content)
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
    }

    /// Has to come with every copy.
    private static let license = """
        MIT License

        Copyright (c) 2018 Daniel Høyer Iversen

        Permission is hereby granted, free of charge, to any person obtaining a copy of this \
        software and associated documentation files (the "Software"), to deal in the \
        Software without restriction, including without limitation the rights to use, copy, \
        modify, merge, publish, distribute, sublicense, and/or sell copies of the Software, \
        and to permit persons to whom the Software is furnished to do so, subject to the \
        following conditions:

        The above copyright notice and this permission notice shall be included in all \
        copies or substantial portions of the Software.

        THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, \
        INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A \
        PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT \
        HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF \
        CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE \
        OR THE USE OR OTHER DEALINGS IN THE SOFTWARE.
        """
}

#if targetEnvironment(simulator)
    #Preview {
        NavigationStack { AboutView() }
    }
#endif
