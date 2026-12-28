//
//  CurtainPlan.swift
//  SwitchBot for WatchOS Watch App
//
//  The delay and the schedules stored in the curtain. They run without the
//  watch, and the SwitchBot app edits the same ones: every change starts from
//  what the curtain has now, and is read back afterwards.
//

import Foundation
import Observation
import WatchKit

@Observable
final class CurtainPlan {
    static let maxSchedules = 5

    /// Nil until they have been read.
    private(set) var schedules: [CurtainSchedule]?
    private(set) var delay: CurtainDelay?
    private(set) var isBusy = false
    private(set) var isSaving = false
    /// When the last change was saved.
    private(set) var savedAt: Date?
    /// What the schedules should be, after saving them has failed halfway.
    private(set) var unsaved: [CurtainSchedule]?
    /// Why the last reading or change failed, until the user has seen it.
    var failure: CurtainError?

    @ObservationIgnored private let transport: any CurtainTransport

    init(transport: any CurtainTransport) {
        self.transport = transport
    }

    /// Reads everything from the curtain.
    func load() async {
        _ = await run {
            try await read()
            unsaved = nil
        }
    }

    // MARK: Changes. They return whether the curtain has saved them.

    @discardableResult
    func setDelay(_ newDelay: CurtainDelay) async -> Bool {
        await change {
            _ = try await request(CurtainPlanCommand.setDelay(newDelay))
            try await read()
            // The curtain counts whole seconds.
            guard delay?.bytes == newDelay.bytes else { throw CurtainError.planNotSaved }
        }
    }

    @discardableResult
    func cancelDelay() async -> Bool {
        await change {
            _ = try await request(CurtainPlanCommand.cancelDelay)
            try await read()
            guard delay == nil else { throw CurtainError.planNotSaved }
        }
    }

    @discardableResult
    func add(_ schedule: CurtainSchedule) async -> Bool {
        await change {
            let old = try currentSchedules()
            guard old.count < Self.maxSchedules else { throw CurtainError.planFull }
            try await store(old + [schedule], changed: old.count..<old.count + 1)
        }
    }

    @discardableResult
    func replace(_ index: Int, with schedule: CurtainSchedule) async -> Bool {
        let known = schedules
        return await change {
            var new = try currentSchedules()
            guard new == known, new.indices.contains(index) else { throw CurtainError.planChanged }
            new[index] = schedule
            try await store(new, changed: index..<index + 1)
        }
    }

    @discardableResult
    func remove(_ index: Int) async -> Bool {
        let known = schedules
        return await change {
            var new = try currentSchedules()
            guard new == known, new.indices.contains(index) else { throw CurtainError.planChanged }
            new.remove(at: index)
            try await store(new, changed: index..<new.count)
        }
    }

    /// Writes all schedules once more after a failure.
    @discardableResult
    func saveAgain() async -> Bool {
        guard let unsaved else { return false }
        return await change { try await store(unsaved, changed: unsaved.indices) }
    }

    // MARK: Steps

    private func run(_ operation: () async throws -> Void) async -> Bool {
        guard !isBusy else { return false }
        isBusy = true
        failure = nil
        defer { isBusy = false }
        do {
            try await operation()
            return true
        } catch {
            failure = error as? CurtainError ?? .disconnected
            return false
        }
    }

    private func change(_ operation: () async throws -> Void) async -> Bool {
        isSaving = true
        defer { isSaving = false }
        let isSaved = await run {
            try await read()
            // Nothing else sets the curtain's clock, and it may have drifted.
            _ = try await request(CurtainPlanCommand.setClock(.now))
            do {
                try await operation()
            } catch {
                // Show what the curtain ended up with, if it still answers.
                try? await read()
                throw error
            }
        }
        if isSaved {
            savedAt = .now
            unsaved = nil
        }
        WKInterfaceDevice.current().play(isSaved ? .success : .failure)
        return isSaved
    }

    private func currentSchedules() throws -> [CurtainSchedule] {
        guard let schedules else { throw CurtainError.planChanged }
        return schedules
    }

    private func store(_ new: [CurtainSchedule], changed: Range<Int>) async throws {
        unsaved = new
        for index in changed {
            _ = try await request(CurtainPlanCommand.setSchedule(new[index], at: index))
        }
        // Writing a schedule makes it the last one: the curtain forgets those
        // behind it until it is told how many there are.
        _ = try await request(CurtainPlanCommand.setScheduleCount(new.count))
        try await read()
        guard schedules == new else { throw CurtainError.planNotSaved }
    }

    private func read() async throws {
        let summary = try CurtainPlanSummary(
            payload: try await request(CurtainPlanCommand.summaryRequest))
        guard !summary.isPair else { throw CurtainError.pairUnsupported }

        var schedules: [CurtainSchedule] = []
        for index in 0..<summary.scheduleCount {
            let payload = try await request(CurtainPlanCommand.scheduleRequest(index))
            guard let schedule = CurtainSchedule(bytes: payload) else { throw CurtainError.rejected }
            schedules.append(schedule)
        }
        var delay: CurtainDelay?
        if summary.hasDelay {
            delay = CurtainDelay(bytes: try await request(CurtainPlanCommand.delayRequest))
        }
        self.schedules = schedules
        self.delay = delay
    }

    private func request(_ packet: Data) async throws -> [UInt8] {
        try CurtainPlanCommand.payload(try await transport.send(packet))
    }
}
