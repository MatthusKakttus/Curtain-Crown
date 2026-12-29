//
//  CurtainView.swift
//  Curtain Crown Watch App
//
//  Controls one curtain. The Digital Crown picks a position, which has to be
//  confirmed: brushing against the crown must not move a curtain.
//

import SwiftUI
import WatchKit

struct CurtainView: View {
    let curtain: Curtain

    @AppStorage("speed") private var speed = CurtainSpeed.standard
    /// The crown's value, and the value it has when nobody is turning it. They
    /// count steps, not percents: how far the crown has to be turned depends on
    /// the size of the range.
    @State private var crown = 0.0
    @State private var crownAtRest = 0.0

    private static let percentPerStep = 5.0
    private static let choiceLifetime = Duration.seconds(8)

    /// The position picked with the crown and not confirmed yet.
    private var choice: Int? {
        guard abs(crown - crownAtRest) >= 0.5 else { return nil }
        let position = Self.position(atStep: crown)
        return position == curtain.position ? nil : position
    }

    /// The crown's value briefly goes past either end of its range.
    static func position(atStep step: Double) -> Int {
        min(100, max(0, Int(step.rounded() * percentPerStep)))
    }

    var body: some View {
        VStack(spacing: 4) {
            Spacer(minLength: 0)
            reading
            Spacer(minLength: 0)
            controls
        }
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                NavigationLink {
                    CurtainOptionsView(curtain: curtain, speed: $speed)
                } label: {
                    Label("Options", systemImage: "ellipsis")
                }
            }
        }
        .focusable()
        .digitalCrownRotation($crown, from: 0, through: 100 / Self.percentPerStep, sensitivity: .medium)
        .onChange(of: curtain.position, initial: true) {
            // A moving curtain must not pull the crown back while it is turned.
            if crown == crownAtRest { restCrown() }
        }
        .task { await curtain.refresh() }
        .task(id: crown) {
            try? await Task.sleep(for: Self.choiceLifetime)
            if !Task.isCancelled { restCrown() }
        }
        .alert(
            "Command Failed",
            isPresented: Binding(
                get: { curtain.failure != nil },
                set: { if !$0 { curtain.failure = nil } }),
            presenting: curtain.failure
        ) { _ in
            Button("OK") {}
        } message: { failure in
            Text(failure.localizedDescription)
        }
    }

    private var reading: some View {
        VStack(spacing: 0) {
            // Not a navigation title: between two buttons the end of the name,
            // which tells curtains apart, would be cut off.
            HStack(spacing: 4) {
                Text(verbatim: curtain.name)
                if speed != .standard {
                    Image(systemName: speed.symbol)
                        .accessibilityLabel(speed.name)
                }
            }
            .font(.footnote)
            .foregroundStyle(.secondary)
            .lineLimit(1)
            Group {
                if let position = choice ?? curtain.position {
                    Text(position.formatted(.percent))
                } else {
                    Text(verbatim: "–")
                }
            }
            .font(.system(size: 40, weight: .semibold, design: .rounded).monospacedDigit())
            .foregroundStyle(choice == nil ? Color.primary : Color.accentColor)

            CurtainStatusText(curtain: curtain, showsPosition: false)
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
    }

    private var controls: some View {
        HStack(spacing: 6) {
            if let choice {
                pause
                    .containerRelativeFrame(.horizontal, count: 3, spacing: 6)
                Button { send(.move(to: choice)) } label: {
                    Text("Move Here")
                        .font(.headline)
                        .foregroundStyle(.black)
                }
                .buttonStyle(.borderedProminent)
            } else {
                Button { send(.open) } label: {
                    Label("Open", systemImage: "curtains.open")
                }
                pause
                Button { send(.close) } label: {
                    Label("Close", systemImage: "curtains.closed")
                }
            }
        }
        .labelStyle(.iconOnly)
        .font(.title3)
        .buttonStyle(.bordered)
    }

    private var pause: some View {
        Button { send(.stop) } label: {
            Label("Pause", systemImage: "pause.fill")
        }
        .tint(.blue)
    }

    private func send(_ command: CurtainCommand) {
        restCrown()
        WKInterfaceDevice.current().play(.click)
        Task { await curtain.perform(command, speed: speed) }
    }

    private func restCrown() {
        crown = Double(curtain.position ?? 0) / Self.percentPerStep
        crownAtRest = crown
    }
}

/// What the curtain is doing, in a few words.
struct CurtainStatusText: View {
    let curtain: Curtain
    /// Whether a half-open curtain is described by its position.
    let showsPosition: Bool

    var body: some View {
        if curtain.isSending {
            Text("Sending…")
        } else if curtain.isMoving {
            switch curtain.direction {
            case .opening: Text("Opening…")
            case .closing: Text("Closing…")
            case nil: Text("Moving…")
            }
        } else if curtain.isCalibrated == false {
            Text("Not calibrated")
        } else {
            switch curtain.position {
            case nil: Text("Unknown")
            case 0: Text("Closed")
            case 100: Text("Open")
            case let position?:
                if showsPosition {
                    Text("\(position.formatted(.percent)) open")
                } else {
                    Text("Partly open")
                }
            }
        }
    }
}

#if targetEnvironment(simulator)
    #Preview {
        NavigationStack {
            CurtainView(curtain: .simulated())
        }
    }
#endif
