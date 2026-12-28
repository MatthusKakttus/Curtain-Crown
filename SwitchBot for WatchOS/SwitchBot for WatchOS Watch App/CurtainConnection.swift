//
//  CurtainConnection.swift
//  SwitchBot for WatchOS Watch App
//
//  The Bluetooth link to one curtain: connects when there is something to send,
//  and hangs up once it has been idle for a while.
//

import CoreBluetooth
import Foundation

/// Sends one packet to a curtain and returns its reply.
protocol CurtainTransport: AnyObject {
    func send(_ packet: Data) async throws -> Data
    /// Hangs up, unless a packet is still waiting for its reply.
    func disconnect()
}

enum CurtainError: LocalizedError {
    case bluetoothUnavailable
    case unreachable
    case disconnected
    case noReply
    case unsupported
    case rejected
    case planChanged
    case planNotSaved
    case planFull
    case pairUnsupported

    var errorDescription: String? {
        switch self {
        case .bluetoothUnavailable: String(localized: "Bluetooth is not available.")
        case .unreachable: String(localized: "The curtain is out of range.")
        case .disconnected: String(localized: "The connection to the curtain was lost.")
        case .noReply: String(localized: "The curtain did not answer.")
        case .unsupported: String(localized: "This device cannot be controlled.")
        case .rejected: String(localized: "The curtain refused the command.")
        case .planChanged:
            String(localized: "It was changed elsewhere in the meantime. Check it and try again.")
        case .planNotSaved: String(localized: "The curtain did not save the change.")
        case .planFull: String(localized: "The curtain has no room for another schedule.")
        case .pairUnsupported: String(localized: "This is not available for a pair of curtains.")
        }
    }

    fileprivate var isWorthRetrying: Bool {
        switch self {
        case .disconnected, .noReply: true
        default: false
        }
    }
}

/// An answer that arrives through a delegate callback, or fails after a while.
final class PendingReply<Value: Sendable> {
    private var continuation: CheckedContinuation<Value, any Error>?
    private var timeout: Task<Void, Never>?

    func wait(
        for duration: Duration, orThrow error: CurtainError, after start: () -> Void
    ) async throws -> Value {
        try await withCheckedThrowingContinuation { continuation in
            self.continuation = continuation
            timeout = Task { [weak self] in
                try? await Task.sleep(for: duration)
                if !Task.isCancelled {
                    self?.finish(.failure(error))
                }
            }
            start()
        }
    }

    /// Does nothing when nobody is waiting.
    func finish(_ result: Result<Value, any Error>) {
        timeout?.cancel()
        timeout = nil
        let waiting = continuation
        continuation = nil
        waiting?.resume(with: result)
    }
}

final class CurtainConnection: NSObject, CurtainTransport {
    private static let service = CBUUID(string: "CBA20D00-224D-11E6-9FB8-0002A5D5C51B")
    private static let writeCharacteristic = CBUUID(string: "CBA20002-224D-11E6-9FB8-0002A5D5C51B")
    private static let notifyCharacteristic = CBUUID(string: "CBA20003-224D-11E6-9FB8-0002A5D5C51B")

    private static let maxAttempts = 3
    private static let retryDelay = Duration.milliseconds(250)
    private static let connectTimeout = Duration.seconds(10)
    private static let replyTimeout = Duration.seconds(5)
    /// Staying connected makes the next command immediate, but it drains the
    /// curtain's battery and keeps the SwitchBot app and hubs out.
    private static let idleDelay = Duration.milliseconds(8500)

    private let central: CBCentralManager
    private var peripheral: CBPeripheral
    /// Set once the link is ready to carry commands.
    private var writable: CBCharacteristic?
    private let setup = PendingReply<Void>()
    private let reply = PendingReply<Data>()
    /// The last operation queued: a curtain answers one packet at a time.
    private var queueTail: Task<Void, Never>?
    private var pendingCount = 0
    private var idleTimer: Task<Void, Never>?

    init(central: CBCentralManager, peripheral: CBPeripheral) {
        self.central = central
        self.peripheral = peripheral
    }

    // MARK: Sending

    func send(_ packet: Data) async throws -> Data {
        idleTimer?.cancel()
        pendingCount += 1
        defer {
            pendingCount -= 1
            if pendingCount == 0 { startIdleTimer() }
        }

        let previous = queueTail
        let operation = Task {
            await previous?.value
            return try await self.sendRetrying(packet)
        }
        queueTail = Task { _ = await operation.result }
        return try await operation.value
    }

    private func sendRetrying(_ packet: Data) async throws -> Data {
        var attempt = 1
        while true {
            do {
                let writable = try await connect()
                return try await reply.wait(for: Self.replyTimeout, orThrow: .noReply) {
                    peripheral.writeValue(
                        packet, for: writable,
                        type: writable.properties.contains(.writeWithoutResponse)
                            ? .withoutResponse : .withResponse)
                }
            } catch {
                // Starting over with a new connection also keeps a late reply
                // from being taken for the answer to the next packet.
                close()
                guard attempt < Self.maxAttempts,
                    (error as? CurtainError)?.isWorthRetrying == true
                else { throw error }
                attempt += 1
                try await Task.sleep(for: Self.retryDelay)
            }
        }
    }

    // MARK: Link

    private func connect() async throws -> CBCharacteristic {
        guard central.state == .poweredOn else { throw CurtainError.bluetoothUnavailable }
        if let writable { return writable }

        // The previous link has to be gone, or its end would be reported as
        // the end of the new one.
        for _ in 0..<30 where peripheral.state == .disconnecting {
            try await Task.sleep(for: .milliseconds(100))
        }
        try await setup.wait(for: Self.connectTimeout, orThrow: .unreachable) {
            peripheral.delegate = self
            central.connect(peripheral)
        }
        guard let writable else { throw CurtainError.disconnected }
        return writable
    }

    func disconnect() {
        guard pendingCount == 0 else { return }
        close()
    }

    private func close() {
        idleTimer?.cancel()
        writable = nil
        if peripheral.state != .disconnected {
            central.cancelPeripheralConnection(peripheral)
        }
    }

    private func startIdleTimer() {
        idleTimer?.cancel()
        idleTimer = Task { [weak self] in
            try? await Task.sleep(for: Self.idleDelay)
            if !Task.isCancelled {
                self?.disconnect()
            }
        }
    }

    // MARK: Events passed on by the scanner

    /// Core Bluetooth hands out a new object after Bluetooth was turned off.
    func adopt(_ newPeripheral: CBPeripheral) {
        guard newPeripheral !== peripheral, pendingCount == 0 else { return }
        writable = nil
        peripheral = newPeripheral
    }

    func didConnect() {
        peripheral.discoverServices([Self.service])
    }

    func didDisconnect() {
        // A leftover from the previous link, while a new one is on its way.
        guard peripheral.state != .connecting, peripheral.state != .connected else { return }
        linkLost()
    }

    func linkLost() {
        writable = nil
        setup.finish(.failure(CurtainError.disconnected))
        reply.finish(.failure(CurtainError.disconnected))
    }
}

extension CurtainConnection: CBPeripheralDelegate {
    func peripheral(_ peripheral: CBPeripheral, didDiscoverServices error: (any Error)?) {
        guard let service = peripheral.services?.first(where: { $0.uuid == Self.service }) else {
            setup.finish(.failure(CurtainError.unsupported))
            return
        }
        peripheral.discoverCharacteristics(
            [Self.writeCharacteristic, Self.notifyCharacteristic], for: service)
    }

    func peripheral(
        _ peripheral: CBPeripheral, didDiscoverCharacteristicsFor service: CBService,
        error: (any Error)?
    ) {
        guard
            let notify = service.characteristics?.first(where: {
                $0.uuid == Self.notifyCharacteristic
            })
        else {
            setup.finish(.failure(CurtainError.unsupported))
            return
        }
        peripheral.setNotifyValue(true, for: notify)
    }

    func peripheral(
        _ peripheral: CBPeripheral, didUpdateNotificationStateFor characteristic: CBCharacteristic,
        error: (any Error)?
    ) {
        guard characteristic.isNotifying else {
            setup.finish(.failure(CurtainError.disconnected))
            return
        }
        guard
            let write = characteristic.service?.characteristics?.first(where: {
                $0.uuid == Self.writeCharacteristic
            })
        else {
            setup.finish(.failure(CurtainError.unsupported))
            return
        }
        writable = write
        setup.finish(.success(()))
    }

    func peripheral(
        _ peripheral: CBPeripheral, didUpdateValueFor characteristic: CBCharacteristic,
        error: (any Error)?
    ) {
        guard characteristic.uuid == Self.notifyCharacteristic, let value = characteristic.value
        else { return }
        reply.finish(.success(value))
    }
}
