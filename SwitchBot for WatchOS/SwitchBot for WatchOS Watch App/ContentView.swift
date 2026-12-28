//
//  ContentView.swift
//  SwitchBot for WatchOS Watch App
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
                .navigationDestination(for: Curtain.ID.self) { id in
                    if let curtain = scanner.curtains.first(where: { $0.id == id }) {
                        CurtainView(curtain: curtain)
                    }
                }
        }
    }

    @ViewBuilder
    private var content: some View {
        switch scanner.bluetoothState {
        case .poweredOff:
            ContentUnavailableView(
                "Bluetooth Is Off", systemImage: "antenna.radiowaves.left.and.right.slash",
                description: Text("Turn it on in Settings to control your curtains."))
        case .unauthorized:
            ContentUnavailableView(
                "No Bluetooth Access", systemImage: "lock",
                description: Text("Allow it for SwitchBot in Settings, under Privacy & Security."))
        case .unsupported:
            ContentUnavailableView(
                "Bluetooth Not Available", systemImage: "antenna.radiowaves.left.and.right.slash")
        default:
            if scanner.curtains.isEmpty {
                searching
            } else {
                List(scanner.curtains) { curtain in
                    NavigationLink(value: curtain.id) {
                        CurtainRow(curtain: curtain)
                    }
                }
            }
        }
    }

    private var searching: some View {
        VStack(spacing: 8) {
            ProgressView()
                .frame(height: 40)
            Text("Looking for a Curtain 3…")
                .font(.headline)
            Text("Stay close to it.")
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
        .multilineTextAlignment(.center)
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
