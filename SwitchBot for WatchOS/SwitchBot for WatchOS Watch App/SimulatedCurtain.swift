//
//  SimulatedCurtain.swift
//  SwitchBot for WatchOS Watch App
//
//  A curtain that answers like a real one, for the simulator and previews.
//

#if targetEnvironment(simulator)
    import Foundation

    final class SimulatedCurtain: CurtainTransport {
        private static func percentPerSecond(_ speed: UInt8) -> Double {
            switch CurtainSpeed(code: speed) {
            case .quietDrift: 2
            case .silent: 6
            default: 12
            }
        }

        private var startPosition = 100.0
        private var target = 100.0
        private var speed = percentPerSecond(0)
        private var startDate = Date.now

        /// What follows the status byte in the replies.
        private var delay: [UInt8] = []
        private var slots: [[UInt8]] = [
            [0x80, 0x1F, 0x06, 0x1E, 0x01, 0x05, 0xFF, 0x00],
            [0x01, 0x7F, 0x11, 0x00, 0x01, 0x05, 0xFF, 0x46],
        ]

        /// The others are still in their slots, but do not count.
        private lazy var scheduleCount = slots.count

        /// The position as the device counts it: 0 is open.
        private var position: Double {
            let travelled = Date.now.timeIntervalSince(startDate) * speed
            let distance = target - startPosition
            return abs(distance) <= travelled
                ? target : startPosition + (distance < 0 ? -travelled : travelled)
        }

        func send(_ packet: Data) async throws -> Data {
            try await Task.sleep(for: .milliseconds(150))
            let bytes = [UInt8](packet)
            switch (bytes[1], Array(bytes.dropFirst(2))) {
            case (0x02, _):
                let isMoving = position != target
                return Data([
                    1, 84, 12, 1, 0, isMoving ? (target < position ? 0x05 : 0x06) : 0x04,
                    UInt8(position), UInt8(scheduleCount),
                ])
            case (0x08, let rest):
                return Data([1] + slots[Int(rest[0] >> 4)])
            case (0x09, let rest) where rest[0] == 0x02:
                scheduleCount = min(Int(rest[1]), slots.count)
            case (0x09, let rest):
                let index = Int(rest[0] >> 4)
                if index == slots.count { slots.append([]) }
                slots[index] = Array(rest.dropFirst())
                scheduleCount = index + 1
            case (0x0F, let rest) where rest.starts(with: [0x46, 0x81]):
                return Data([1, delay.isEmpty ? 0 : 0x40, UInt8(scheduleCount), 1, 0, 84])
            case (0x0F, let rest) where rest.starts(with: [0x46, 0x06]):
                return Data([1] + delay)
            case (0x0F, let rest) where rest.starts(with: [0x45, 0x06]):
                delay = Array(rest.dropFirst(3))
            case (0x0F, let rest) where rest.starts(with: [0x45, 0x01]):
                switch rest[2] {
                case 0x00: move(to: position)
                case 0x05: move(to: Double(rest[4]), speed: Self.percentPerSecond(rest[3]))
                default: move(to: Double(rest[4]))
                }
            default:
                break
            }
            return Data([1])
        }

        func disconnect() {}

        private func move(to newTarget: Double, speed newSpeed: Double = percentPerSecond(0)) {
            startPosition = position
            startDate = .now
            target = newTarget
            speed = newSpeed
        }
    }

    extension Curtain {
        static func simulated() -> Curtain {
            let curtain = Curtain(
                id: UUID(), name: String(localized: "Demo Curtain"), transport: SimulatedCurtain())
            curtain.update(
                CurtainStatus(position: 0, isMoving: false, battery: 84, isCalibrated: true))
            return curtain
        }
    }
#endif
