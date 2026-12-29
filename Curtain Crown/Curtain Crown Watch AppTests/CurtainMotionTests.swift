//
//  CurtainMotionTests.swift
//  Curtain Crown Watch AppTests
//
//  The estimate, replayed on what a real Curtain 3 reported at each speed.
//

import Foundation
import Testing
@testable import Curtain_Crown_Watch_App

struct CurtainMotionTests {
    struct Recording: Sendable {
        var speed: CurtainSpeed
        var direction: CurtainDirection
        var target: Int
        /// Seconds since the command, and the position.
        var readings: [(Double, Int)]
    }

    static let recordings = [
        Recording(
            speed: .standard, direction: .closing, target: 50,
            readings: [
                (0.57, 100), (1.14, 100), (1.71, 100), (2.29, 96), (2.86, 90), (3.43, 85),
                (3.99, 80), (4.56, 73), (5.17, 68), (5.74, 62), (6.31, 57), (6.88, 50),
                (7.45, 50), (8.02, 50), (8.59, 50),
            ]),
        Recording(
            speed: .silent, direction: .opening, target: 75,
            readings: [
                (0.53, 50), (1.11, 50), (1.71, 50), (2.27, 51), (2.85, 54), (3.41, 57),
                (3.98, 61), (4.56, 64), (5.12, 67), (5.7, 71), (6.26, 74), (6.83, 76),
                (7.4, 76), (7.97, 76), (8.55, 76),
            ]),
        Recording(
            speed: .quietDrift, direction: .opening, target: 100,
            readings: [
                (0.53, 76), (1.1, 76), (1.68, 76), (2.25, 76), (2.85, 76), (3.42, 76),
                (3.99, 76), (4.55, 76), (5.13, 76), (5.7, 76), (6.26, 76), (6.83, 76),
                (7.4, 76), (7.98, 76), (8.54, 76), (9.11, 76), (9.69, 76), (10.25, 76),
                (10.83, 76), (11.39, 76), (11.99, 77), (12.56, 78), (13.14, 78), (13.71, 78),
                (14.28, 79), (14.84, 79), (15.41, 79),
            ]),
        Recording(
            speed: .standard, direction: .opening, target: 100,
            readings: [
                (0.56, 80), (1.14, 80), (1.7, 80), (2.28, 84), (2.84, 91), (3.42, 96),
                (3.98, 100), (4.55, 100), (5.13, 100), (5.7, 100),
            ]),
    ]

    /// Also when the guess is far off, as on a much shorter or longer rail.
    @Test(arguments: recordings, [0.4, 1, 2.5])
    func runsSmoothly(recording: Recording, guess: Double) throws {
        let start = ContinuousClock.now
        let first = try #require(recording.readings.first)
        var motion = CurtainMotion(
            from: first.1, direction: recording.direction, target: recording.target,
            speed: recording.speed, rate: recording.speed.typicalRate * guess, now: start)
        let sign = recording.direction == .opening ? 1 : -1
        var shown = first.1
        var time = 0.0
        var last = first.1
        var hasStarted = false
        for reading in recording.readings {
            while time < reading.0 {
                let position = motion.position(at: start + .seconds(time))
                let step = (position - shown) * sign
                #expect(step >= 0, "went back at \(time)")
                #expect(step <= 4, "jumped at \(time)")
                shown = position
                time += 0.1
            }
            let fits = motion.read(reading.1, at: start + .seconds(time))
            #expect(fits)
            last = reading.1
            // The first step can only be seen after it was made.
            if guess == 1, hasStarted { #expect(abs(shown - last) <= 5, "off at \(time)") }
            hasStarted = last != first.1
        }
        #expect(abs(motion.position(at: start + .seconds(time + 1.5)) - last) <= (guess == 1 ? 2 : 4))
    }

    @Test func waitsForTheMotor() {
        let start = ContinuousClock.now
        var motion = CurtainMotion(
            from: 10, direction: .opening, speed: .quietDrift, rate: 5, now: start)
        for second in 1...12 {
            let fits2 = motion.read(10, at: start + .seconds(second))
            #expect(fits2)
            #expect(motion.position(at: start + .seconds(second + 1)) == 10)
        }
    }

    @Test func doesNotRunAwayWithoutReadings() {
        let start = ContinuousClock.now
        var motion = CurtainMotion(
            from: 0, direction: .opening, speed: .standard, rate: 10, now: start)
        _ = motion.read(0, at: start)
        _ = motion.read(10, at: start + .seconds(1))
        #expect(motion.position(at: start + .seconds(60)) <= 30)
        let fits3 = motion.read(99, at: start + .seconds(61))
        #expect(fits3)
        #expect(motion.position(at: start + .seconds(90)) == 99)
    }

    @Test func noticesThatTheCurtainTurnedAround() {
        let start = ContinuousClock.now
        var motion = CurtainMotion(
            from: 50, direction: .opening, speed: nil, rate: 10, now: start)
        let fits4 = motion.read(45, at: start)
        #expect(fits4)
        let fits5 = motion.read(25, at: start + .seconds(1))
        #expect(!fits5)
    }

    @Test(arguments: [(-1.0, 0), (-0.4, 0), (0.0, 0), (9.6, 50), (20.0, 100), (21.0, 100)])
    @MainActor func crownStaysInRange(step: Double, position: Int) {
        #expect(CurtainView.position(atStep: step) == position)
    }
}
