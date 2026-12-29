//
//  ContentView.swift
//  Curtain Crown Watch App
//
//  The curtains nearby, or why there are none.
//

import CoreBluetooth
import SwiftUI

struct ContentView: View {
    let scanner: CurtainScanner

    var body: some View {
        NavigationStack {
            content
                .navigationTitle("Curtains")
                .toolbar {
                    ToolbarItem(placement: .topBarLeading) {
                        NavigationLink {
                            AboutView()
                        } label: {
                            Label("About", systemImage: "info")
                        }
                    }
                }
                .navigationDestination(for: Curtain.ID.self) { id in
                    if let curtain = scanner.curtains.first(where: { $0.id == id }) {
                        CurtainView(curtain: curtain)
                    }
                }
        }
    }

    @ViewBuilder
    private var content: some View {
        if scanner.showsDemo {
            list
        } else {
            switch scanner.bluetoothState {
            case .poweredOff:
                message(
                    "Bluetooth Is Off", systemImage: "antenna.radiowaves.left.and.right.slash",
                    "Turn it on in Settings to control your curtains.")
            case .unauthorized:
                message(
                    "No Bluetooth Access", systemImage: nil,
                    "Allow it in Settings, Privacy & Security, Bluetooth. Greyed out? Use your iPhone.")
            case .unsupported:
                message(
                    "Bluetooth Not Available",
                    systemImage: "antenna.radiowaves.left.and.right.slash", nil)
            default:
                if scanner.curtains.isEmpty {
                    message(
                        "Looking for a Curtain 3…", systemImage: nil, "Stay close to it.",
                        isSearching: true)
                } else {
                    list
                }
            }
        }
    }

    private var list: some View {
        List(scanner.curtains) { curtain in
            NavigationLink(value: curtain.id) {
                CurtainRow(curtain: curtain)
            }
        }
    }

    /// Why there is no curtain.
    private func message(
        _ title: LocalizedStringKey, systemImage: String?, _ description: LocalizedStringKey?,
        isSearching: Bool = false
    ) -> some View {
        ScrollView {
            // The button has to fit on the smallest watch.
            VStack(spacing: 4) {
                if let systemImage {
                    Image(systemName: systemImage)
                        .font(.title3)
                        .foregroundStyle(.secondary)
                } else if isSearching {
                    ProgressView()
                        .frame(height: 20)
                }
                Text(title)
                    .font(.headline)
                if let description {
                    Text(description)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                Button("Try the Demo") { scanner.showDemo() }
                    .controlSize(.small)
            }
            .multilineTextAlignment(.center)
        }
    }
}

private struct CurtainRow: View {
    let curtain: Curtain

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(verbatim: curtain.name)
                .font(.headline)
            HStack {
                CurtainStatusText(curtain: curtain, showsPosition: true)
                Spacer()
                if let battery = curtain.battery {
                    Label {
                        Text(battery.formatted(.percent))
                    } icon: {
                        Image(systemName: battery <= 20 ? "battery.25percent" : "battery.100percent")
                    }
                    .labelStyle(.titleAndIcon)
                    .foregroundStyle(battery <= 20 ? Color.red : Color.secondary)
                    .accessibilityLabel("Battery \(battery.formatted(.percent))")
                }
            }
            .font(.footnote)
            .foregroundStyle(.secondary)
        }
    }
}

#if targetEnvironment(simulator)
    #Preview {
        let scanner = CurtainScanner()
        ContentView(scanner: scanner)
            .onAppear { scanner.start() }
    }
#endif
