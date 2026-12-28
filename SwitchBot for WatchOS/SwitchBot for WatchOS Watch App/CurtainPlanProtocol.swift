//
//  CurtainPlanProtocol.swift
//  SwitchBot for WatchOS Watch App
//
//  The bytes of the delay and the schedules a Curtain 3 keeps, which
//  pySwitchbot does not cover. Checked on a Curtain 3 with firmware 1.2.
//
//  The curtain only knows UTC, times and weekdays alike.
//

import Foundation

/// The delay: one move, made once.
nonisolated struct CurtainDelay: Equatable, Sendable {
    var due: Date
    var speed: CurtainSpeed
    var position: Int

    init(due: Date, speed: CurtainSpeed, position: Int) {
        self.due = due
        self.speed = speed
        self.position = position
    }

    /// Reads what follows the status byte of a reply. Nil without a delay.
    init?(bytes: [UInt8]) {
        guard bytes.count >= 9, let position = CurtainMove.position(bytes.dropFirst(5)),
            let speed = CurtainSpeed(code: bytes[4])
        else { return nil }
        let seconds = bytes.prefix(4).reduce(UInt32(0)) { $0 << 8 | UInt32($1) }
        guard seconds != 0 else { return nil }
        self.init(due: Date(timeIntervalSince1970: Double(seconds)), speed: speed, position: position)
    }

    var bytes: [UInt8] {
        UInt32(due.timeIntervalSince1970).bigEndianBytes + [speed.code]
            + CurtainMove.bytes(position: position)
    }
}

/// A schedule. The bytes are kept as they are: whatever the app does not know
/// about has to survive being moved to another slot.
nonisolated struct CurtainSchedule: Equatable, Sendable {
    /// Eight bytes: flags and speed, days, hour, minute, and the move.
    private(set) var bytes: [UInt8]

    private static let onFlag: UInt8 = 0x80
    private static let speedMask: UInt8 = 0x0F
    private static let onceFlag: UInt8 = 0x80

    /// Reads what follows the status byte of a reply.
    init?(bytes: [UInt8]) {
        guard bytes.count >= 4 else { return nil }
        self.bytes = bytes
    }

    init(time: CurtainTime, speed: CurtainSpeed, position: Int, isOn: Bool = true) {
        bytes = [0, 0, 0, 0] + CurtainMove.bytes(position: position)
        self.time = time
        self.speed = speed
        self.isOn = isOn
    }

    /// Whether the app understands all of it: solar charging uses schedules of
    /// its own, and a pair of curtains has longer moves.
    var isEditable: Bool {
        bytes[0] & ~(Self.onFlag | Self.speedMask) == 0
            && CurtainSpeed(code: bytes[0] & Self.speedMask) != nil
            && bytes[2] < 24 && bytes[3] < 60 && position != nil
    }

    var isOn: Bool {
        get { bytes[0] & Self.onFlag != 0 }
        set { bytes[0] = newValue ? bytes[0] | Self.onFlag : bytes[0] & ~Self.onFlag }
    }

    var speed: CurtainSpeed {
        get { CurtainSpeed(code: bytes[0] & Self.speedMask) ?? .standard }
        set { bytes[0] = bytes[0] & ~Self.speedMask | newValue.code }
    }

    var position: Int? {
        get { CurtainMove.position(bytes.dropFirst(4)) }
        set { bytes = bytes.prefix(4) + CurtainMove.bytes(position: newValue ?? 0) }
    }

    /// In UTC. Without weekdays it happens once.
    var time: CurtainTime {
        get {
            CurtainTime(
                minutes: Int(bytes[2]) * 60 + Int(bytes[3]),
                weekdays: bytes[1] & Self.onceFlag != 0 ? [] : Weekdays(rawValue: bytes[1]))
        }
        set {
            bytes[1] = newValue.weekdays.isEmpty ? Self.onceFlag : newValue.weekdays.rawValue
            bytes[2] = UInt8(newValue.minutes / 60)
            bytes[3] = UInt8(newValue.minutes % 60)
        }
    }
}

/// The days of a schedule. The curtain starts with Monday, unlike some
/// other SwitchBot devices.
nonisolated struct Weekdays: OptionSet, Hashable, Sendable {
    let rawValue: UInt8

    static let all = Weekdays(rawValue: 0x7F)
    static let workdays = Weekdays(rawValue: 0b001_1111)
    static let weekend = Weekdays(rawValue: 0b110_0000)

    /// From a weekday of `Calendar`: 1 is Sunday.
    static func day(_ weekday: Int) -> Weekdays {
        Weekdays(rawValue: 1 << UInt8((weekday + 5) % 7))
    }

    func shifted(by days: Int) -> Weekdays {
        let shift = UInt8(((days % 7) + 7) % 7)
        return Weekdays(rawValue: (rawValue << shift | rawValue >> (7 - shift)) & 0x7F)
    }
}

/// A time of day and the weekdays it applies to.
nonisolated struct CurtainTime: Equatable, Sendable {
    var minutes: Int
    var weekdays: Weekdays

    private static let minutesPerDay = 1440

    /// Around midnight the weekdays move along with the time.
    func shifted(byMinutes offset: Int) -> CurtainTime {
        let total = minutes + offset
        let day = Int((Double(total) / Double(Self.minutesPerDay)).rounded(.down))
        return CurtainTime(
            minutes: total - day * Self.minutesPerDay, weekdays: weekdays.shifted(by: day))
    }
}

/// The move at the end of a delay or schedule, for a single curtain.
private nonisolated enum CurtainMove {
    /// Action 1, kind 5. The speed is given by the delay or schedule itself.
    private static let header: [UInt8] = [0x01, 0x05, 0xFF]

    static func bytes(position: Int) -> [UInt8] { header + [UInt8(flipped(position))] }

    static func position(_ bytes: ArraySlice<UInt8>) -> Int? {
        guard bytes.count == 4, bytes.prefix(2) == header.prefix(2)[...], let last = bytes.last,
            last <= 100
        else { return nil }
        return flipped(Int(last))
    }
}

nonisolated enum CurtainPlanCommand {
    static let summaryRequest = Data([0x57, 0x0F, 0x46, 0x81, 0x01])
    static let delayRequest = Data([0x57, 0x0F, 0x46, 0x06])
    static let cancelDelay = Data([0x57, 0x0F, 0x45, 0x06, 0x00])

    static func setDelay(_ delay: CurtainDelay) -> Data {
        Data([0x57, 0x0F, 0x45, 0x06, 0x01] + delay.bytes)
    }

    static func scheduleRequest(_ index: Int) -> Data { Data([0x57, 0x08, slot(index)]) }

    static func setSchedule(_ schedule: CurtainSchedule, at index: Int) -> Data {
        Data([0x57, 0x09, slot(index)] + schedule.bytes)
    }

    static func setScheduleCount(_ count: Int) -> Data { Data([0x57, 0x09, 0x02, UInt8(count)]) }

    static func setClock(_ date: Date) -> Data {
        Data([0x57, 0x00, 0x05, 0x01] + UInt64(date.timeIntervalSince1970).bigEndianBytes)
    }

    /// What follows the status byte, unless the curtain refused.
    static func payload(_ reply: Data) throws -> [UInt8] {
        guard let status = reply.first, status == 0x01 || status == 0x06 else {
            throw CurtainError.rejected
        }
        return Array(reply.dropFirst())
    }

    private static func slot(_ index: Int) -> UInt8 { UInt8(index) << 4 | 0x06 }
}

/// How many schedules there are, and whether there is a delay.
nonisolated struct CurtainPlanSummary: Equatable, Sendable {
    var hasDelay: Bool
    var scheduleCount: Int
    var isPair: Bool

    init(payload: [UInt8]) throws {
        guard payload.count >= 3 else { throw CurtainError.rejected }
        hasDelay = payload[0] & 0x40 != 0
        scheduleCount = Int(payload[1] & 0x0F)
        isPair = payload[2] > 1
    }
}

private nonisolated extension FixedWidthInteger {
    var bigEndianBytes: [UInt8] { withUnsafeBytes(of: bigEndian) { Array($0) } }
}
