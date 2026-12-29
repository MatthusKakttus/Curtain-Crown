//
//  CurtainScannerTests.swift
//  Curtain Crown Watch AppTests
//

import Foundation
import Testing
@testable import Curtain_Crown_Watch_App

@MainActor
struct CurtainScannerTests {
    @Test func theDemoIsThereOnceAndWorks() async throws {
        let scanner = CurtainScanner()
        #expect(scanner.curtains.isEmpty)
        scanner.showDemo()
        scanner.showDemo()
        #expect(scanner.curtains.count == 1)

        let demo = try #require(scanner.curtains.first)
        await demo.perform(.open)
        #expect(demo.failure == nil)
        #expect(demo.isMoving)
        await demo.plan.load()
        #expect(demo.plan.schedules?.count == 2)
        #expect(await demo.plan.remove(0))
        #expect(demo.plan.schedules?.count == 1)
    }

    @Test func theDelayOfTheDemoRuns() async {
        let demo = Curtain.simulated()
        let due = Date.now.addingTimeInterval(6)
        #expect(await demo.plan.setDelay(CurtainDelay(due: due, speed: .standard, position: 100)))
        try? await Task.sleep(for: .seconds(max(0, due.timeIntervalSinceNow)))
        await demo.plan.load()
        #expect(demo.plan.delay == nil)
        await demo.refresh()
        #expect(demo.isMoving)
        #expect(demo.direction == .opening)
    }
}
