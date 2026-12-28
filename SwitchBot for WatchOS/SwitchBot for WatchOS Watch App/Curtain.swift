//
//  Curtain.swift
//  SwitchBot for WatchOS Watch App
//
//  One curtain: what is known about it, and the commands it takes.
//

import Foundation
import Observation

@Observable
final class Curtain: Identifiable {
    let id: UUID
    let name: String
    /// 0 is closed, 100 is open. An estimate while the curtain moves.
    private(set) var position: Int?
    private(set) var battery: Int?
    private(set) var isCalibrated: Bool?
    private(set) var isMoving = false
    /// Unknown until a curtain that something else set in motion has moved.
    private(set) var direction: CurtainDirection?
    /// Whether a command is on its way to the curtain.
    private(set) var isSending = false
    /// Why the last command failed, until the user has seen it.
    var failure: CurtainError?
    /// The delay and the schedules kept by the curtain itself.
    let plan: CurtainPlan

    @ObservationIgnored private let transport: any CurtainTransport
    @ObservationIgnored private let pollInterval: Duration
    @ObservationIgnored private var pollTask: Task<Void, Never>?
    /// Tells a command apart from the newer one that replaced it.
    @ObservationIgnored private var commandNumber = 0
    /// The motor takes a moment to start, and until then the curtain reports
    /// that it is standing still.
    @ObservationIgnored private var startsMovingBefore: ContinuousClock.Instant?
    private static let startDelay = Duration.seconds(3)
    /// The same the other way round, after a pause.
    @ObservationIgnored private var standsStillBefore: ContinuousClock.Instant?
    private static let stopDelay = Duration.seconds(4)

    @ObservationIgnored private var motion: CurtainMotion? {
        didSet { if direction != motion?.direction { direction = motion?.direction } }
    }
    @ObservationIgnored private var motionTask: Task<Void, Never>?
    /// What was measured at each speed, for the next estimate.
    @ObservationIgnored private var rates: [CurtainSpeed: Double] = [:]
    /// Until when advertisements may still describe a movement that is over:
    /// they lag behind by several seconds.
    @ObservationIgnored private var outdatedUntil: ContinuousClock.Instant?
    private static let advertisementLag = Duration.seconds(15)

    init(
        id: UUID, name: String, transport: any CurtainTransport,
        pollInterval: Duration = .milliseconds(500)
    ) {
        self.id = id
        self.name = name
        self.transport = transport
        self.pollInterval = pollInterval
        plan = CurtainPlan(transport: transport)
    }

    // MARK: Commands

    func perform(_ command: CurtainCommand, speed: CurtainSpeed = .standard) async {
        stopFollowing()
        commandNumber += 1
        let number = commandNumber
        isSending = true
        failure = nil

        do {
            var isAccepted = false
            for packet in command.packets(speed: speed) {
                let reply = try await transport.send(packet)
                // A newer command took over: finishing this one would undo it.
                guard number == commandNumber else { return }
                isAccepted = CurtainCommand.isAccepted(reply) || isAccepted
            }
            guard isAccepted else { throw CurtainError.rejected }
            isSending = false
            commandAccepted(command, speed: speed)
        } catch {
            guard number == commandNumber else { return }
            isSending = false
            failure = error as? CurtainError ?? .disconnected
        }
    }

    /// Asks the curtain for its status. A failure is silent: advertisements
    /// keep the status up to date as well.
    func refresh() async {
        guard !isSending, pollTask == nil else { return }
        try? await poll()
        if isMoving, !isSending, pollTask == nil { follow() }
    }

    /// Stops following the curtain when the app leaves the screen.
    func suspend() {
        stopFollowing()
        // Hanging up now would interrupt the saving of a schedule.
        if !plan.isBusy { transport.disconnect() }
    }

    private func commandAccepted(_ command: CurtainCommand, speed: CurtainSpeed) {
        standsStillBefore = nil
        let target: Int
        switch command {
        case .stop:
            stopped(at: position)
            standsStillBefore = .now + Self.stopDelay
            follow()
            return
        case .open: target = 100
        case .close: target = 0
        case .move(let position): target = position
        }
        if target != position {
            isMoving = true
            startsMovingBefore = .now + Self.startDelay
            motion = position.map {
                newMotion(from: $0, target > $0 ? .opening : .closing, target: target, speed: speed)
            }
        }
        follow()
    }

    // MARK: Status

    /// Takes an advertisement, unless the curtain itself is being asked: that
    /// is more recent, and mixing both makes the position jump back and forth.
    func update(_ status: CurtainStatus) {
        updateDetails(status)
        guard !isSending, pollTask == nil else { return }
        if let deadline = outdatedUntil, .now < deadline {
            guard !status.isMoving, abs(status.position - (position ?? status.position)) <= 1
            else { return }
        }
        outdatedUntil = nil
        apply(status)
    }

    // Advertisements arrive several times a second: only real changes may
    // redraw the screen.
    private func updateDetails(_ status: CurtainStatus) {
        if let battery = status.battery, battery != self.battery { self.battery = battery }
        if let isCalibrated = status.isCalibrated, isCalibrated != self.isCalibrated {
            self.isCalibrated = isCalibrated
        }
    }

    private func apply(_ status: CurtainStatus) {
        let now = ContinuousClock.now
        if let deadline = startsMovingBefore, now < deadline,
            !status.isMoving || (status.direction != nil && status.direction != direction)
        {
            // Still about to start, or to turn around.
            return
        }
        if status.isMoving, let deadline = standsStillBefore, now < deadline { return }
        standsStillBefore = nil
        guard status.isMoving else {
            stopped(at: status.position)
            return
        }
        startsMovingBefore = nil
        if !isMoving { isMoving = true }

        let known = position ?? status.position
        let isExpected = status.direction == nil || status.direction == motion?.direction
        if !isExpected || motion?.read(status.position, at: now) != true {
            guard
                let direction = status.direction
                    ?? (status.position == known
                        ? nil : status.position > known ? .opening : .closing)
            else { return show(status.position) }
            // Something else has set it in motion.
            let start = abs(status.position - known) <= 10 ? known : status.position
            motion = newMotion(from: start, direction)
            _ = motion?.read(status.position, at: now)
        }
        showMotion()
    }

    private func newMotion(
        from position: Int, _ direction: CurtainDirection, target: Int? = nil,
        speed: CurtainSpeed? = nil
    ) -> CurtainMotion {
        CurtainMotion(
            from: position, direction: direction, target: target, speed: speed,
            rate: speed.flatMap { rates[$0] } ?? (speed ?? .standard).typicalRate, now: .now)
    }

    /// Moves the position on screen until the curtain stops.
    private func showMotion() {
        if let motion { show(motion.position(at: .now)) }
        guard motionTask == nil else { return }
        motionTask = Task { [weak self] in
            while !Task.isCancelled, let motion = self?.motion {
                self?.show(motion.position(at: .now))
                try? await Task.sleep(for: .milliseconds(100))
            }
        }
    }

    private func show(_ newPosition: Int?) {
        if position != newPosition { position = newPosition }
    }

    private func stopped(at newPosition: Int?) {
        startsMovingBefore = nil
        motionTask?.cancel()
        motionTask = nil
        if let motion, let speed = motion.speed { rates[speed] = motion.rate }
        motion = nil
        if isMoving { isMoving = false }
        show(newPosition)
    }

    private func poll() async throws {
        let reply = try await transport.send(CurtainCommand.basicInfoRequest)
        if !Task.isCancelled, let status = CurtainStatus(basicInfo: reply) {
            updateDetails(status)
            // A command sent in the meantime makes this one outdated.
            if !isSending { apply(status) }
        }
    }

    /// Polls until the curtain stands still.
    private func follow() {
        stopFollowing()
        pollTask = Task { [weak self, pollInterval] in
            repeat {
                try? await Task.sleep(for: pollInterval)
                guard !Task.isCancelled else { return }
                do {
                    try await self?.poll()
                } catch {
                    guard !Task.isCancelled else { return }
                    // Unknown from here on; the next advertisement tells.
                    self?.stopped(at: self?.position)
                    self?.pollTask = nil
                    return
                }
            } while !Task.isCancelled && (self?.isMoving == true || self?.standsStillBefore != nil)
            guard !Task.isCancelled else { return }
            self?.pollTask = nil
            self?.outdatedUntil = .now + Self.advertisementLag
        }
    }

    private func stopFollowing() {
        pollTask?.cancel()
        pollTask = nil
    }
}
