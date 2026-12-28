//
//  SwitchBot_for_WatchOSApp.swift
//  SwitchBot for WatchOS Watch App
//

import SwiftUI

@main
struct SwitchBot_for_WatchOS_Watch_AppApp: App {
    @State private var scanner = CurtainScanner()
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            ContentView(scanner: scanner)
        }
        .onChange(of: scenePhase, initial: true) { _, phase in
            switch phase {
            case .active: scanner.start()
            case .background: scanner.stop()
            default: break
            }
        }
    }
}
