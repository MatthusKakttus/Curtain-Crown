//
//  DelayView.swift
//  Curtain Crown Watch App
//
//  The pending delay, or the choices for a new one.
//

import SwiftUI

struct DelayView: View {
    let plan: CurtainPlan

    @State private var minutes = 15
    @State private var position = 100
    @State private var speed: CurtainSpeed

    init(plan: CurtainPlan, speed: CurtainSpeed) {
        self.plan = plan
        _speed = State(initialValue: speed)
    }

    var body: some View {
        List {
            if let delay = plan.delay {
                pending(delay)
            } else {
                choices
            }
            PlanFailure(plan: plan)
        }
        // Back to the top when one takes the place of the other.
        .id(plan.delay == nil)
        .disabled(plan.isBusy)
        .progress(of: plan)
        .navigationTitle("Delay")
        .task(id: plan.delay) {
            // Once it has run, the curtain has none anymore.
            guard let delay = plan.delay else { return }
            try? await Task.sleep(for: .seconds(max(0, delay.due.timeIntervalSinceNow) + 3))
            if !Task.isCancelled { await plan.load() }
        }
    }

    @ViewBuilder
    private func pending(_ delay: CurtainDelay) -> some View {
        Section {
            VStack(alignment: .leading) {
                Text(timerInterval: min(.now, delay.due)...delay.due)
                    .font(.system(.title, design: .rounded).monospacedDigit())
                    .foregroundStyle(Color.accentColor)
                Text("\(positionName(delay.position)) at \(delay.due.formatted(date: .omitted, time: .shortened))")
                Label(delay.speed.name, systemImage: delay.speed.symbol)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
        Button("Cancel Delay", role: .destructive) {
            Task { await plan.cancelDelay() }
        }
    }

    @ViewBuilder
    private var choices: some View {
        Section {
            WheelsLink(
                title: "Wait",
                value: Text(
                    Duration.seconds(minutes * 60),
                    format: .units(allowed: [.hours, .minutes], width: .abbreviated))
            ) {
                DurationWheels(minutes: $minutes)
            }
            PositionPicker(position: $position)
            Picker("Speed", selection: $speed) { SpeedOptions() }
                .pickerStyle(.navigationLink)
        }
        Button("Start") {
            let due = Date.now.addingTimeInterval(Double(minutes * 60))
            Task { await plan.setDelay(CurtainDelay(due: due, speed: speed, position: position)) }
        }
        .disabled(minutes == 0)
    }
}

#if targetEnvironment(simulator)
    #Preview {
        NavigationStack {
            DelayView(plan: Curtain.simulated().plan, speed: .standard)
        }
    }
#endif
