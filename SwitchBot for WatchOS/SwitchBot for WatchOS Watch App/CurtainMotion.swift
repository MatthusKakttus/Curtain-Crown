//
//  CurtainMotion.swift
//  SwitchBot for WatchOS Watch App
//
//  Estimates where a moving curtain is between two readings, so that the
//  position on screen runs smoothly and never backwards.
//

import Foundation

nonisolated enum CurtainDirection: Sendable {
    case opening
    case closing

    fileprivate var sign: Double { self == .opening ? 1 : -1 }
    fileprivate var end: Int { self == .opening ? 100 : 0 }
}

nonisolated struct CurtainMotion: Sendable {
    typealias Instant = ContinuousClock.Instant

    let direction: CurtainDirection
    /// Nil when something else has set the curtain in motion.
    let speed: CurtainSpeed?
    private let target: Int
    /// In percent per second, a guess until it has been measured.
    private(set) var rate: Double

    /// What is on screen, and how fast it changes from there.
    private var shown: Double
    private var shownAt: Instant
    private var velocity = 0.0

    private var firstReading: Int?
    /// The furthest one: a little less than that is an old advertisement.
    private var furthestReading: Int?
    /// The first reading that differed. The motor starts late: after a second
    /// or two, and after more than ten in QuietDrift.
    private var start: (position: Int, time: Instant)?

    /// How long it takes to make up for a wrong estimate, in seconds.
    private static let correctionTime = 1.5
    /// How far to go on without a new reading, in seconds.
    private static let maxLead = 2.0
    /// A reading this far behind means that the curtain has turned around.
    private static let reversal = 20.0

    init(
        from position: Int, direction: CurtainDirection, target: Int? = nil, speed: CurtainSpeed?,
        rate: Double, now: Instant
    ) {
        self.direction = direction
        self.target = target ?? direction.end
        self.speed = speed
        self.rate = rate
        shown = Double(position)
        shownAt = now
    }

    func position(at now: Instant) -> Int { Int(estimate(at: now).rounded()) }

    /// Returns false when the reading does not fit this motion.
    mutating func read(_ position: Int, at now: Instant) -> Bool {
        let estimate = estimate(at: now)
        let sign = direction.sign
        let furthest = max(estimate * sign, Double(furthestReading ?? position) * sign)
        guard Double(position) * sign > furthest - Self.reversal else { return false }
        let behind = (Double(position) - estimate) * sign
        shown = estimate
        shownAt = now
        if Double(position) * sign >= Double(furthestReading ?? position) * sign {
            furthestReading = position
        }

        guard let firstReading else {
            firstReading = position
            return true
        }
        if start == nil, position != firstReading { start = (position, now) }
        guard let start else { return true }

        let travelled = Double(abs(position - start.position))
        let time = (now - start.time) / .seconds(1)
        // Close to the target the curtain slows down.
        if travelled >= 3, time >= 1, abs(position - target) > 2 { rate = travelled / time }
        velocity = max(0, rate + behind / Self.correctionTime)
        return true
    }

    private func estimate(at now: Instant) -> Double {
        guard let furthestReading, velocity > 0 else { return shown }
        let sign = direction.sign
        let moved = shown * sign + velocity * ((now - shownAt) / .seconds(1))
        let furthest = min(
            Double(furthestReading) * sign + rate * Self.maxLead,
            // The target only shows once the curtain says that it is there.
            max(Double(target) * sign - 1, Double(furthestReading) * sign))
        return max(shown * sign, min(moved, furthest)) * sign
    }
}

nonisolated extension CurtainSpeed {
    /// Percent per second, measured on one curtain. The length of the rail
    /// matters, so this is only where an estimate starts.
    var typicalRate: Double {
        switch self {
        case .standard: 10
        case .silent: 6
        case .quietDrift: 0.7
        }
    }
}
