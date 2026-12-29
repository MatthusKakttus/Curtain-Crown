//
//  CurtainOptionsView.swift
//  Curtain Crown Watch App
//
//  The speed used by the buttons, and the way to the delay and the schedules.
//

import SwiftUI

struct CurtainOptionsView: View {
    let curtain: Curtain
    @Binding var speed: CurtainSpeed

    private var plan: CurtainPlan { curtain.plan }

    var body: some View {
        List {
            Section("Speed") {
                Picker("Speed", selection: $speed) { SpeedOptions() }
                    .labelsHidden()
                    .pickerStyle(.inline)
            }
            Section("Stored in the Curtain") {
                NavigationLink {
                    DelayView(plan: plan, speed: speed)
                } label: {
                    row("Delay", systemImage: "timer") {
                        if let delay = plan.delay {
                            Text(delay.due, style: .time)
                        } else {
                            Text("None")
                        }
                    }
                }
                NavigationLink {
                    SchedulesView(plan: plan, speed: speed)
                } label: {
                    row("Schedules", systemImage: "calendar") {
                        Text("\(plan.schedules?.count(where: \.isOn) ?? 0) on")
                    }
                }
            }
            .disabled(plan.schedules == nil)
            PlanFailure(plan: plan)
        }
        .navigationTitle("Options")
        .task { await plan.load() }
    }

    private func row(
        _ title: LocalizedStringKey, systemImage: String, @ViewBuilder value: () -> some View
    ) -> some View {
        Label {
            VStack(alignment: .leading) {
                Text(title)
                Group {
                    if plan.schedules != nil {
                        value()
                    } else if plan.isBusy {
                        Text("Reading…")
                    } else {
                        Text("Unknown")
                    }
                }
                .font(.footnote)
                .foregroundStyle(.secondary)
            }
        } icon: {
            Image(systemName: systemImage)
        }
    }
}

/// Why the curtain's delay and schedules could not be read or changed.
struct PlanFailure: View {
    let plan: CurtainPlan

    var body: some View {
        if let failure = plan.failure {
            Section {
                Text(failure.localizedDescription)
                    .font(.footnote)
                    .foregroundStyle(.red)
                if plan.unsaved != nil {
                    Button("Save Again") {
                        Task { await plan.saveAgain() }
                    }
                }
                Button("Read Again") {
                    Task { await plan.load() }
                }
            }
        }
    }
}

/// Tells that a change is being saved, and that it has been.
private struct PlanProgress: ViewModifier {
    let plan: CurtainPlan

    @State private var showsSaved = false
    private static let duration = 2.0

    func body(content: Content) -> some View {
        content
            .overlay(alignment: .bottom) {
                if plan.isSaving {
                    capsule { Label { Text("Saving…") } icon: { ProgressView().frame(width: 16, height: 16) } }
                } else if showsSaved {
                    capsule {
                        Label("Saved", systemImage: "checkmark.circle.fill")
                            .foregroundStyle(.green)
                    }
                }
            }
            .animation(.default, value: showsSaved)
            // Runs as well when the editor closes and this screen comes back.
            .task(id: plan.savedAt) {
                guard let savedAt = plan.savedAt else { return }
                let left = Self.duration + savedAt.timeIntervalSinceNow
                guard left > 0 else { return }
                showsSaved = true
                try? await Task.sleep(for: .seconds(left))
                showsSaved = false
            }
    }

    private func capsule(@ViewBuilder _ label: () -> some View) -> some View {
        label()
            .font(.footnote.weight(.semibold))
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .background(.thickMaterial, in: .capsule)
            .allowsHitTesting(false)
    }
}

extension View {
    func progress(of plan: CurtainPlan) -> some View { modifier(PlanProgress(plan: plan)) }
}

struct SpeedOptions: View {
    var body: some View {
        ForEach(CurtainSpeed.allCases, id: \.self) { speed in
            Label {
                Text(verbatim: speed.name)
            } icon: {
                Image(systemName: speed.symbol).imageScale(.small)
            }
            .tag(speed)
        }
    }
}

/// A list row that opens wheels on a page of their own: inside a list, the
/// minutes do not reliably get the crown.
struct WheelsLink<Wheels: View>: View {
    let title: LocalizedStringKey
    let value: Text
    @ViewBuilder let wheels: () -> Wheels

    var body: some View {
        NavigationLink {
            wheels()
                .navigationTitle(title)
        } label: {
            VStack(alignment: .leading) {
                Text(title)
                value
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
    }
}

struct TimeWheels: View {
    /// Since midnight.
    @Binding var minutes: Int

    /// On a day without a clock change, when an hour would be missing.
    private static let midnight =
        Calendar.current.date(from: DateComponents(year: 2001, month: 1, day: 1)) ?? .now

    private var date: Binding<Date> {
        Binding {
            Self.midnight.addingTimeInterval(Double(minutes * 60))
        } set: {
            let time = Calendar.current.dateComponents([.hour, .minute], from: $0)
            minutes = (time.hour ?? 0) * 60 + (time.minute ?? 0)
        }
    }

    var body: some View {
        DatePicker("Time", selection: date, displayedComponents: .hourAndMinute)
            .labelsHidden()
    }
}

/// Not a `DatePicker`, which would show AM or PM.
struct DurationWheels: View {
    @Binding var minutes: Int

    private var hour: Binding<Int> {
        Binding { minutes / 60 } set: { minutes = $0 * 60 + minutes % 60 }
    }
    private var minute: Binding<Int> {
        Binding { minutes % 60 } set: { minutes = minutes / 60 * 60 + $0 }
    }

    var body: some View {
        HStack {
            Picker("Hours", selection: hour) {
                ForEach(0..<24, id: \.self) { Text("\($0) h").tag($0) }
            }
            Picker("Minutes", selection: minute) {
                ForEach(0..<60, id: \.self) { Text("\($0) min").tag($0) }
            }
        }
        .pickerStyle(.wheel)
    }
}

struct PositionPicker: View {
    @Binding var position: Int

    private var options: [Int] {
        // The SwitchBot app allows any percentage.
        Set(stride(from: 0, through: 100, by: 5)).union([position]).sorted(by: >)
    }

    var body: some View {
        Picker("Position", selection: $position) {
            ForEach(options, id: \.self) { Text(positionName($0)).tag($0) }
        }
        .pickerStyle(.navigationLink)
    }
}

func positionName(_ position: Int) -> String {
    switch position {
    case 0: String(localized: "Closed")
    case 100: String(localized: "Open")
    default: String(localized: "\(position.formatted(.percent)) open")
    }
}

extension CurtainSpeed {
    var name: String {
        switch self {
        case .standard: String(localized: "Standard")
        case .silent: String(localized: "Silent")
        // SwitchBot's name for it, the same in every language.
        case .quietDrift: "QuietDrift"
        }
    }

    var symbol: String {
        switch self {
        case .standard: "hare.fill"
        case .silent: "tortoise.fill"
        case .quietDrift: "moon.fill"
        }
    }
}

#if targetEnvironment(simulator)
    #Preview {
        NavigationStack {
            CurtainOptionsView(curtain: .simulated(), speed: .constant(.standard))
        }
    }
#endif
