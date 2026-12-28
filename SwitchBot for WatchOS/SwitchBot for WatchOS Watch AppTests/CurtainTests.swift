//
//  CurtainTests.swift
//  SwitchBot for WatchOS Watch AppTests
//

import Foundation
import Testing
@testable import SwitchBot_for_WatchOS_Watch_App

/// Records what is sent and replies from a closure.
@MainActor
final class FakeTransport: CurtainTransport {
    var sent: [Data] = []
    var reply: (Data) async throws -> Data = { _ in Data([1]) }

    func send(_ packet: Data) async throws -> Data {
        sent.append(packet)
        return try await reply(packet)
    }

    func disconnect() {}
}

@MainActor
struct CurtainTests {
    private let transport = FakeTransport()
    private let curtain: Curtain

    init() {
        curtain = Curtain(
            id: UUID(), name: "Test", transport: transport, pollInterval: .milliseconds(10))
    }

    private func waitUntil(_ condition: () -> Bool) async throws {
        for _ in 0..<300 where !condition() {
            try await Task.sleep(for: .milliseconds(10))
        }
        #expect(condition())
    }

    private static func info(devicePosition: UInt8, moving: Bool) -> Data {
        Data([1, 80, 20, 1, 0, moving ? 0x05 : 0x04, devicePosition, 0])
    }

    @Test func directionFollowsThePosition() {
        curtain.update(CurtainStatus(position: 0, isMoving: true))
        #expect(curtain.isMoving)
        #expect(curtain.direction == nil)
        curtain.update(CurtainStatus(position: 40, isMoving: true))
        #expect(curtain.direction == .opening)
        // A little back is an old advertisement, a lot is another direction.
        curtain.update(CurtainStatus(position: 35, isMoving: true))
        #expect(curtain.direction == .opening)
        curtain.update(CurtainStatus(position: 10, isMoving: true))
        #expect(curtain.direction == .closing)
        curtain.update(CurtainStatus(position: 5, isMoving: false))
        #expect(!curtain.isMoving)
        #expect(curtain.direction == nil)
        #expect(curtain.position == 5)
    }

    @Test func missingValuesKeepTheOldOnes() {
        curtain.update(
            CurtainStatus(position: 0, isMoving: false, battery: 73, isCalibrated: true))
        curtain.update(CurtainStatus(position: 1, isMoving: false))
        #expect(curtain.battery == 73)
        #expect(curtain.isCalibrated == true)
    }

    @Test func openIsFollowedUntilTheCurtainStops() async throws {
        curtain.update(CurtainStatus(position: 0, isMoving: false))
        var infos = [
            // Not started yet: this must not count as having stopped.
            Self.info(devicePosition: 100, moving: false),
            Self.info(devicePosition: 60, moving: true),
            Self.info(devicePosition: 0, moving: false),
        ]
        transport.reply = { packet in
            packet == CurtainCommand.basicInfoRequest ? infos.removeFirst() : Data([1])
        }

        await curtain.perform(.open)
        #expect(curtain.failure == nil)
        #expect(curtain.isMoving)
        #expect(curtain.direction == .opening)
        #expect(Array(transport.sent.prefix(2)) == CurtainCommand.open.packets(speed: .standard))

        try await waitUntil { !curtain.isMoving }
        #expect(curtain.position == 100)
        #expect(infos.isEmpty)
    }

    @Test func oneAcceptedSpellingIsEnough() async {
        transport.reply = { Data([$0.count == 7 && $0[4] == 0x05 ? 1 : 5]) }
        await curtain.perform(.close)
        #expect(curtain.failure == nil)
    }

    @Test func refusedCommand() async {
        transport.reply = { _ in Data([5]) }
        await curtain.perform(.open)
        #expect(curtain.failure == .rejected)
        #expect(!curtain.isMoving)
        #expect(!curtain.isSending)
    }

    @Test func failedCommand() async {
        transport.reply = { _ in throw CurtainError.unreachable }
        await curtain.perform(.open)
        #expect(curtain.failure == .unreachable)
        #expect(!curtain.isSending)
    }

    @Test func stopReplacesACommandStillBeingSent() async throws {
        var release: CheckedContinuation<Void, Never>?
        transport.reply = { packet in
            if packet == CurtainCommand.open.packets(speed: .standard)[0] {
                await withCheckedContinuation { release = $0 }
            }
            return Data([1])
        }
        let opening = Task { await curtain.perform(.open) }
        try await waitUntil { release != nil }
        await curtain.perform(.stop)
        release?.resume()
        await opening.value

        #expect(!transport.sent.contains(CurtainCommand.open.packets(speed: .standard)[1]))
        #expect(!curtain.isMoving)
        #expect(!curtain.isSending)
    }

    /// The curtain advertises old positions while it moves, and after that.
    @Test func advertisementsDoNotDisturbAMovement() async throws {
        curtain.update(CurtainStatus(position: 0, isMoving: false))
        var devicePosition = 100
        var shown: [Int] = []
        transport.reply = { [curtain] packet in
            guard packet == CurtainCommand.basicInfoRequest else { return Data([1]) }
            curtain.update(CurtainStatus(position: 5, isMoving: true, battery: 40))
            shown.append(curtain.position ?? -1)
            devicePosition = max(0, devicePosition - 2)
            return Self.info(devicePosition: UInt8(devicePosition), moving: devicePosition > 0)
        }
        await curtain.perform(.open)
        try await waitUntil { !curtain.isMoving }
        #expect(shown == shown.sorted())
        #expect(curtain.position == 100)

        curtain.update(CurtainStatus(position: 92, isMoving: true))
        curtain.update(CurtainStatus(position: 92, isMoving: false))
        #expect(!curtain.isMoving)
        #expect(curtain.position == 100)
        // Up to date again: from here on they count.
        curtain.update(CurtainStatus(position: 100, isMoving: false))
        curtain.update(CurtainStatus(position: 60, isMoving: false))
        #expect(curtain.position == 60)
    }

    @Test func afterAPauseTheCurtainRunsOut() async throws {
        curtain.update(CurtainStatus(position: 40, isMoving: true))
        var infos = [
            Self.info(devicePosition: 58, moving: true),
            Self.info(devicePosition: 57, moving: true),
            Self.info(devicePosition: 57, moving: false),
        ]
        transport.reply = { [curtain] packet in
            guard packet == CurtainCommand.basicInfoRequest else { return Data([1]) }
            #expect(!curtain.isMoving)
            return infos.removeFirst()
        }
        await curtain.perform(.stop)
        try await waitUntil { infos.isEmpty }
        try await waitUntil { curtain.position == 43 }
        #expect(!curtain.isMoving)
    }

    @Test func aLostConnectionEndsTheMovement() async throws {
        curtain.update(CurtainStatus(position: 0, isMoving: false))
        transport.reply = { packet in
            if packet == CurtainCommand.basicInfoRequest { throw CurtainError.disconnected }
            return Data([1])
        }
        await curtain.perform(.open)
        try await waitUntil { !curtain.isMoving }
        #expect(curtain.failure == nil)
    }
}

@MainActor
struct PendingReplyTests {
    @Test func timesOut() async {
        let pending = PendingReply<Int>()
        await #expect(throws: CurtainError.noReply) {
            try await pending.wait(for: .milliseconds(20), orThrow: .noReply) {}
        }
    }

    @Test func aTimeoutDoesNotOutliveItsAnswer() async throws {
        let pending = PendingReply<Int>()
        let first = try await pending.wait(for: .milliseconds(50), orThrow: .noReply) {
            pending.finish(.success(1))
        }
        let second = try await pending.wait(for: .seconds(5), orThrow: .noReply) {
            Task {
                try? await Task.sleep(for: .milliseconds(150))
                pending.finish(.success(2))
            }
        }
        #expect(first == 1)
        #expect(second == 2)
    }

    @Test func anUnexpectedAnswerIsIgnored() {
        PendingReply<Int>().finish(.success(1))
    }
}
