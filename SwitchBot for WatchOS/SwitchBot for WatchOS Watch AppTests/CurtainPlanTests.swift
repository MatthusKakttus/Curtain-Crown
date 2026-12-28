//
//  CurtainPlanTests.swift
//  SwitchBot for WatchOS Watch AppTests
//
//  The delay and the schedules, checked against what a Curtain 3 with firmware
//  1.2 replied while the SwitchBot app showed the same ones.
//

import Foundation
import Testing
@testable import SwitchBot_for_WatchOS_Watch_App

struct CurtainPlanProtocolTests {
    @Test func schedule() throws {
        let schedule = try #require(
            CurtainSchedule(bytes: [0x81, 0x7F, 0x0B, 0x37, 0x01, 0x05, 0xFF, 0x46]))
        #expect(schedule.isEditable)
        #expect(schedule.isOn)
        #expect(schedule.speed == .quietDrift)
        #expect(schedule.position == 30)
        #expect(schedule.time == CurtainTime(minutes: 11 * 60 + 55, weekdays: .all))
        #expect(
            schedule
                == CurtainSchedule(
                    time: CurtainTime(minutes: 715, weekdays: .all), speed: .quietDrift,
                    position: 30))
    }

    @Test func changingAScheduleKeepsTheRest() throws {
        var schedule = try #require(
            CurtainSchedule(bytes: [0x01, 0x7F, 0x0B, 0x00, 0x01, 0x05, 0xFF, 0x28]))
        #expect(!schedule.isOn)
        schedule.speed = .silent
        #expect(schedule.bytes == [0x02, 0x7F, 0x0B, 0x00, 0x01, 0x05, 0xFF, 0x28])
        schedule.isOn = true
        #expect(schedule.bytes == [0x82, 0x7F, 0x0B, 0x00, 0x01, 0x05, 0xFF, 0x28])
        schedule.position = 0
        #expect(schedule.bytes == [0x82, 0x7F, 0x0B, 0x00, 0x01, 0x05, 0xFF, 0x64])
        #expect(
            hex([CurtainPlanCommand.setSchedule(schedule, at: 4)]) == ["570946827f0b000105ff64"])
    }

    @Test(arguments: [
        // Solar charging, an unknown speed, a pair of curtains, a bad position.
        [0xC0, 0x7F, 0x0B, 0x00, 0x01, 0x05, 0xFF, 0x00],
        [0x83, 0x7F, 0x0B, 0x00, 0x01, 0x05, 0xFF, 0x00],
        [0x80, 0x7F, 0x0B, 0x00, 0x01, 0x04, 0x03, 0xFF, 0x00, 0xFF, 0x00],
        [0x80, 0x7F, 0x0B, 0x00, 0x01, 0x05, 0xFF, 0x65],
        [0x80, 0x7F, 0x18, 0x00, 0x01, 0x05, 0xFF, 0x00],
    ] as [[UInt8]])
    func unknownSchedulesAreNotEditable(bytes: [UInt8]) {
        #expect(CurtainSchedule(bytes: bytes)?.isEditable == false)
    }

    @Test func delay() throws {
        let bytes: [UInt8] = [0x6B, 0x2F, 0x9A, 0x3F, 0x00, 0x01, 0x05, 0xFF, 0x00]
        let delay = try #require(CurtainDelay(bytes: bytes))
        #expect(delay.due == Date(timeIntervalSince1970: 1_798_281_791))
        #expect(delay.speed == .standard)
        #expect(delay.position == 100)
        #expect(delay.bytes == bytes)
        #expect(
            hex([CurtainPlanCommand.setDelay(delay)]) == ["570f4506016b2f9a3f000105ff00"])
        #expect(CurtainDelay(bytes: []) == nil)
        // What is left of a delay that has run, and of one that was cancelled.
        #expect(CurtainDelay(bytes: [0, 0, 0, 0, 0, 1, 5, 255, 0]) == nil)
        #expect(CurtainDelay(bytes: [0, 0, 0, 0, 2, 1, 5, 255, 100]) == nil)
    }

    @Test func clock() {
        let packet = CurtainPlanCommand.setClock(Date(timeIntervalSince1970: 1_798_281_327))
        #expect(hex([packet]) == ["57000501000000006b2f986f"])
    }

    @Test func summary() throws {
        let summary = try CurtainPlanSummary(payload: [0x40, 0x05, 0x01, 0x64, 0x2F, 0, 0])
        #expect(summary.hasDelay)
        #expect(summary.scheduleCount == 5)
        #expect(!summary.isPair)
    }

    @Test(arguments: [
        (420, 60, 360, 0), (30, 60, 1410, -1), (1380, -300, 240, 1), (0, 0, 0, 0),
    ] as [(Int, Int, Int, Int)])
    func weekdaysFollowTheTimeAcrossMidnight(local: Int, offset: Int, utc: Int, days: Int) {
        let monday = CurtainTime(minutes: local, weekdays: .day(2))
        let shifted = monday.shifted(byMinutes: -offset)
        #expect(shifted == CurtainTime(minutes: utc, weekdays: .day(2 + days)))
        #expect(shifted.shifted(byMinutes: offset) == monday)
    }

    @Test func weekdaysWrapAround() {
        #expect(Weekdays.day(1).shifted(by: -1) == .day(7))
        #expect(Weekdays.day(7).shifted(by: 1) == .day(1))
        #expect(Weekdays.all.shifted(by: 3) == .all)
        #expect(Weekdays([]).shifted(by: 1) == [])
    }

    @Test func mondayComesFirst() throws {
        let monday = try #require(
            CurtainSchedule(bytes: [0x01, 0x01, 0x0B, 0x00, 0x01, 0x05, 0xFF, 0x28]))
        #expect(monday.time.weekdays == .day(2))
        #expect(Weekdays.day(1).rawValue == 0x40)
        #expect(Weekdays.workdays == [.day(2), .day(3), .day(4), .day(5), .day(6)])
        #expect(Weekdays.weekend == [.day(1), .day(7)])
    }

    @Test func withoutWeekdaysItHappensOnce() {
        let once = CurtainSchedule(
            time: CurtainTime(minutes: 0, weekdays: []), speed: .standard, position: 0)
        #expect(once.bytes[1] == 0x80)
        #expect(once.time.weekdays.isEmpty)
    }
}

/// The part of a curtain that stores the delay and the schedules.
@MainActor
private final class FakePlanCurtain {
    var delay: [UInt8] = []
    /// Writing one makes it the last: the others stay in memory, uncounted.
    var slots: [[UInt8]] = []
    var count = 0
    var schedules: [[UInt8]] {
        get { Array(slots.prefix(count)) }
        set { (slots, count) = (newValue, newValue.count) }
    }
    var forgetsCount = false
    var chainLength: UInt8 = 1
    var clockWasSet = false
    var ignoresWrites = false

    func reply(_ packet: Data) -> Data {
        let bytes = [UInt8](packet)
        let index = Int(bytes[2] >> 4)
        switch bytes[1] {
        case 0x00: clockWasSet = true
        case 0x08: return Data([1] + slots[index])
        case 0x09 where ignoresWrites: break
        case 0x09 where bytes[2] == 0x02: if !forgetsCount { count = Int(bytes[3]) }
        case 0x09:
            if index == slots.count { slots.append([]) }
            slots[index] = Array(bytes.dropFirst(3))
            count = index + 1
        case 0x0F where bytes[2] == 0x46 && bytes[3] == 0x81:
            return Data([1, delay.isEmpty ? 0 : 0x40, UInt8(schedules.count), chainLength])
        case 0x0F where bytes[2] == 0x46: return Data([1] + delay)
        default: delay = Array(bytes.dropFirst(5))
        }
        return Data([1])
    }
}

@MainActor
struct CurtainPlanTests {
    private let transport = FakeTransport()
    private let device = FakePlanCurtain()
    private let plan: CurtainPlan

    init() {
        plan = CurtainPlan(transport: transport)
        let device = device
        transport.reply = { device.reply($0) }
    }

    private static func schedule(_ hour: Int, flags: UInt8 = 0x80) -> [UInt8] {
        [flags, 0x7F, UInt8(hour), 0, 1, 5, 0xFF, 0]
    }

    private static func new(_ hour: Int) -> CurtainSchedule {
        CurtainSchedule(
            time: CurtainTime(minutes: hour * 60, weekdays: .all), speed: .standard, position: 100)
    }

    @Test func loadOnlyReads() async {
        device.schedules = [Self.schedule(1), Self.schedule(2)]
        device.delay = [0x6B, 0x2F, 0x9A, 0x3F, 0, 1, 5, 0xFF, 0]
        await plan.load()
        #expect(plan.failure == nil)
        #expect(plan.schedules?.map(\.bytes) == device.schedules)
        #expect(plan.delay?.position == 100)
        #expect(transport.sent.allSatisfy { $0[1] == 0x08 || ($0[1] == 0x0F && $0[2] == 0x46) })
    }

    @Test func addAndReplace() async {
        await plan.load()
        #expect(await plan.add(Self.new(5)))
        #expect(await plan.add(Self.new(6)))
        #expect(await plan.replace(0, with: Self.new(7)))
        #expect(device.schedules == [Self.schedule(7), Self.schedule(6)])
        #expect(device.clockWasSet)
    }

    @Test(arguments: 0..<5)
    func replaceKeepsTheOthers(index: Int) async {
        device.schedules = (0..<5).map { Self.schedule($0) }
        var expected = device.schedules
        expected[index] = Self.schedule(20)
        await plan.load()
        #expect(await plan.replace(index, with: Self.new(20)))
        #expect(plan.failure == nil)
        #expect(plan.savedAt != nil)
        #expect(device.schedules == expected)
    }

    @Test func whatWasLostHalfwayCanBeSavedAgain() async {
        device.schedules = (0..<5).map { Self.schedule($0) }
        await plan.load()
        device.forgetsCount = true
        #expect(await !plan.replace(1, with: Self.new(20)))
        #expect(plan.failure == .planNotSaved)
        #expect(plan.savedAt == nil)
        #expect(device.count == 2)

        device.forgetsCount = false
        #expect(await plan.saveAgain())
        #expect(plan.unsaved == nil)
        #expect(device.schedules == [0, 20, 2, 3, 4].map { Self.schedule($0) })
    }

    @Test func thereIsRoomForFive() async {
        device.schedules = (0..<5).map { Self.schedule($0) }
        await plan.load()
        #expect(await !plan.add(Self.new(9)))
        #expect(plan.failure == .planFull)
        #expect(device.schedules.count == 5)
    }

    @Test(arguments: 0..<3)
    func removeKeepsTheOthers(index: Int) async {
        // The second one is unknown to the app and has to stay as it is.
        device.schedules = [Self.schedule(1), Self.schedule(2, flags: 0xC0), Self.schedule(3)]
        var expected = device.schedules
        expected.remove(at: index)
        await plan.load()
        #expect(await plan.remove(index))
        #expect(device.schedules == expected)
        #expect(plan.schedules?.map(\.bytes) == expected)
    }

    @Test func aChangeMadeElsewhereIsNotOverwritten() async {
        device.schedules = [Self.schedule(1), Self.schedule(2)]
        await plan.load()
        device.schedules = [Self.schedule(3)]
        #expect(await !plan.remove(0))
        #expect(plan.failure == .planChanged)
        #expect(device.schedules == [Self.schedule(3)])
        #expect(plan.schedules?.map(\.bytes) == [Self.schedule(3)])
    }

    @Test func aChangeThatWasNotSavedIsReported() async {
        device.schedules = [Self.schedule(1)]
        await plan.load()
        device.ignoresWrites = true
        #expect(await !plan.replace(0, with: Self.new(2)))
        #expect(plan.failure == .planNotSaved)
        #expect(plan.schedules?.map(\.bytes) == [Self.schedule(1)])
    }

    @Test func setAndCancelTheDelay() async {
        let delay = CurtainDelay(due: Date(timeIntervalSince1970: 1_800_000_000.7), speed: .silent, position: 20)
        #expect(await plan.setDelay(delay))
        #expect(plan.delay?.position == 20)
        #expect(plan.delay?.speed == .silent)
        #expect(await plan.cancelDelay())
        #expect(plan.delay == nil)
        #expect(device.delay.isEmpty)
    }

    @Test func aPairIsLeftAlone() async {
        device.chainLength = 2
        await plan.load()
        #expect(plan.failure == .pairUnsupported)
        #expect(plan.schedules == nil)
    }

    @Test func aLostConnectionIsReported() async {
        transport.reply = { _ in throw CurtainError.unreachable }
        await plan.load()
        #expect(plan.failure == .unreachable)
        #expect(!plan.isBusy)
    }
}
