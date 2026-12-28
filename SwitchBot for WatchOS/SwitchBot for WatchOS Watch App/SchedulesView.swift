//
//  SchedulesView.swift
//  SwitchBot for WatchOS Watch App
//
//  The schedules stored in the curtain, and the editor for one of them.
//

import SwiftUI

struct SchedulesView: View {
    let plan: CurtainPlan
    /// What a new schedule starts with.
    let speed: CurtainSpeed

    private var schedules: [CurtainSchedule] { plan.schedules ?? [] }

    var body: some View {
        List {
            ForEach(Array(schedules.enumerated()), id: \.offset) { index, schedule in
                if schedule.isEditable {
                    NavigationLink {
                        ScheduleEditor(plan: plan, index: index, schedule: schedule)
                    } label: {
                        ScheduleRow(schedule: schedule)
                    }
                } else {
                    Text("Managed by the SwitchBot app")
                        .foregroundStyle(.secondary)
                }
            }
            if schedules.count < CurtainPlan.maxSchedules {
                NavigationLink {
                    ScheduleEditor(plan: plan, speed: speed)
                } label: {
                    Label("Add Schedule", systemImage: "plus")
                }
            }
            PlanFailure(plan: plan)
        }
        .disabled(plan.isBusy)
        .progress(of: plan)
        .navigationTitle("Schedules")
    }
}

private struct ScheduleRow: View {
    let schedule: CurtainSchedule

    var body: some View {
        let time = schedule.time.local
        HStack {
            VStack(alignment: .leading) {
                Text(time.date, style: .time)
                    .font(.system(.title3, design: .rounded))
                Group {
                    Text(verbatim: positionName(schedule.position ?? 0))
                    Text(verbatim: time.weekdays.summary)
                }
                .font(.footnote)
                .foregroundStyle(.secondary)
            }
            Spacer()
            if schedule.isOn {
                Image(systemName: schedule.speed.symbol)
                    .foregroundStyle(Color.accentColor)
                    .accessibilityLabel(schedule.speed.name)
            } else {
                Text("Off")
                    .foregroundStyle(.secondary)
            }
        }
        .opacity(schedule.isOn ? 1 : 0.6)
    }
}

struct ScheduleEditor: View {
    let plan: CurtainPlan
    /// Nil for a new schedule.
    let index: Int?

    private let original: CurtainSchedule
    @State private var isOn: Bool
    @State private var hour: Int
    @State private var minute: Int
    @State private var weekdays: Weekdays
    @State private var position: Int
    @State private var speed: CurtainSpeed
    @State private var confirmsDelete = false
    @Environment(\.dismiss) private var dismiss

    init(plan: CurtainPlan, index: Int, schedule: CurtainSchedule) {
        self.init(plan: plan, index: Optional(index), original: schedule)
    }

    init(plan: CurtainPlan, speed: CurtainSpeed) {
        let time = CurtainTime(minutes: 8 * 60, weekdays: .all)
        self.init(
            plan: plan, index: nil,
            original: CurtainSchedule(time: time.utc, speed: speed, position: 100))
    }

    private init(plan: CurtainPlan, index: Int?, original: CurtainSchedule) {
        self.plan = plan
        self.index = index
        self.original = original
        let time = original.time.local
        _isOn = State(initialValue: original.isOn)
        _hour = State(initialValue: time.minutes / 60)
        _minute = State(initialValue: time.minutes % 60)
        _weekdays = State(initialValue: time.weekdays)
        _position = State(initialValue: original.position ?? 100)
        _speed = State(initialValue: original.speed)
    }

    private var edited: CurtainSchedule {
        var schedule = original
        schedule.isOn = isOn
        schedule.time = CurtainTime(minutes: hour * 60 + minute, weekdays: weekdays).utc
        schedule.speed = speed
        if position != original.position { schedule.position = position }
        return schedule
    }

    var body: some View {
        List {
            if index != nil {
                Toggle("On", isOn: $isOn)
            }
            HourMinutePicker(hour: $hour, minute: $minute) {
                // Follows the 12 or 24-hour setting.
                Text(CurtainTime(minutes: $0 * 60, weekdays: []).date, format: .dateTime.hour())
            } minuteLabel: {
                Text($0, format: .number.precision(.integerLength(2)))
            }
            NavigationLink {
                WeekdaysPicker(weekdays: $weekdays)
            } label: {
                VStack(alignment: .leading) {
                    Text("Repeat")
                    Text(verbatim: weekdays.summary)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
            PositionPicker(position: $position)
            Picker("Speed", selection: $speed) { SpeedOptions() }
                .pickerStyle(.navigationLink)
            Section {
                Button("Save") { save() }
                    .disabled(index != nil && edited == original)
                if index != nil {
                    Button("Delete", role: .destructive) { confirmsDelete = true }
                }
            }
            PlanFailure(plan: plan)
        }
        .disabled(plan.isBusy)
        .progress(of: plan)
        .navigationTitle(index == nil ? "New" : "Schedule")
        .confirmationDialog("Delete this schedule?", isPresented: $confirmsDelete) {
            Button("Delete", role: .destructive) {
                finish { await plan.remove(index ?? 0) }
            }
        }
    }

    private func save() {
        let schedule = edited
        finish {
            if let index { await plan.replace(index, with: schedule) } else { await plan.add(schedule) }
        }
    }

    private func finish(_ change: @escaping () async -> Bool) {
        Task {
            // After a change made elsewhere, this may no longer be the same one.
            if await change() || plan.failure == .planChanged { dismiss() }
        }
    }
}

private struct WeekdaysPicker: View {
    @Binding var weekdays: Weekdays

    var body: some View {
        List {
            Section {
                ForEach(Weekdays.localOrder, id: \.self) { day in
                    Toggle(Calendar.current.weekdaySymbols[day - 1], isOn: Binding(
                        get: { weekdays.contains(.day(day)) },
                        set: { isOn in
                            if isOn { weekdays.insert(.day(day)) } else { weekdays.remove(.day(day)) }
                        }))
                }
            } footer: {
                Text("Without any day, it happens once.")
            }
        }
        .navigationTitle("Repeat")
    }
}

extension Weekdays {
    /// Weekdays of `Calendar`, from the first day of the week.
    static var localOrder: [Int] {
        (0..<7).map { (Calendar.current.firstWeekday - 1 + $0) % 7 + 1 }
    }

    var summary: String {
        switch self {
        case []: String(localized: "Once")
        case .all: String(localized: "Every day")
        case .workdays: String(localized: "Weekdays")
        case .weekend: String(localized: "Weekends")
        default:
            Self.localOrder.filter { contains(.day($0)) }
                .map { Calendar.current.shortWeekdaySymbols[$0 - 1] }
                .joined(separator: " ")
        }
    }
}

extension CurtainTime {
    /// The offset of today: the curtain does not know about clock changes, so
    /// after one its schedules really happen an hour earlier or later.
    private static var utcOffset: Int { TimeZone.current.secondsFromGMT() / 60 }

    var local: CurtainTime { shifted(byMinutes: Self.utcOffset) }
    var utc: CurtainTime { shifted(byMinutes: -Self.utcOffset) }

    /// For showing a time that is already local.
    var date: Date {
        Calendar.current.date(bySettingHour: minutes / 60, minute: minutes % 60, second: 0, of: .now)
            ?? .now
    }
}

#if targetEnvironment(simulator)
    #Preview {
        NavigationStack {
            SchedulesView(plan: Curtain.simulated().plan, speed: .standard)
        }
    }
#endif
