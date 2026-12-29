//
//  CurtainScanner.swift
//  Curtain Crown Watch App
//
//  Finds the Curtain 3s nearby and keeps them up to date from what they
//  advertise. Other SwitchBot devices are ignored.
//

import CoreBluetooth
import Foundation
import Observation

@Observable
final class CurtainScanner: NSObject {
    private(set) var curtains: [Curtain] = []
    private(set) var bluetoothState = CBManagerState.unknown

    @ObservationIgnored private var central: CBCentralManager?
    @ObservationIgnored private var connections: [UUID: CurtainConnection] = [:]
    @ObservationIgnored private var isStarted = false
    /// A simulated curtain, until the app is started again.
    private(set) var showsDemo = false

    private static let serviceDataKeys = [CBUUID(string: "FD3D"), CBUUID(string: "0D00")]

    /// Starts looking for curtains. The first call asks for Bluetooth access.
    func start() {
        isStarted = true
        #if targetEnvironment(simulator)
            // The simulator has no Bluetooth.
            bluetoothState = .poweredOn
            showDemo()
        #else
            if central == nil {
                central = CBCentralManager(delegate: self, queue: .main)
            }
            scanIfReady()
        #endif
    }

    func showDemo() {
        guard !showsDemo else { return }
        showsDemo = true
        curtains.append(.simulated())
    }

    func stop() {
        isStarted = false
        if central?.state == .poweredOn {
            central?.stopScan()
        }
        curtains.forEach { $0.suspend() }
    }

    private func scanIfReady() {
        guard isStarted, let central, central.state == .poweredOn else { return }
        // Curtains are recognised by their service data, which a scan cannot
        // filter on. Duplicates carry the position while a curtain moves.
        central.scanForPeripherals(
            withServices: nil, options: [CBCentralManagerScanOptionAllowDuplicatesKey: true])
    }
}

extension CurtainScanner: CBCentralManagerDelegate {
    func centralManagerDidUpdateState(_ central: CBCentralManager) {
        bluetoothState = central.state
        if central.state == .poweredOn {
            scanIfReady()
        } else {
            connections.values.forEach { $0.linkLost() }
        }
    }

    func centralManager(
        _ central: CBCentralManager, didDiscover peripheral: CBPeripheral,
        advertisementData: [String: Any], rssi: NSNumber
    ) {
        let services = advertisementData[CBAdvertisementDataServiceDataKey] as? [CBUUID: Data]
        let serviceData = Self.serviceDataKeys.lazy.compactMap { services?[$0] }.first
        let manufacturerData = CurtainAdvertisement.manufacturerPayload(
            advertisementData[CBAdvertisementDataManufacturerDataKey] as? Data)

        let curtain: Curtain
        if let known = curtains.first(where: { $0.id == peripheral.identifier }) {
            curtain = known
            connections[peripheral.identifier]?.adopt(peripheral)
        } else if CurtainAdvertisement.isCurtain3(serviceData: serviceData) {
            curtain = add(
                peripheral, central: central,
                suffix: CurtainAdvertisement.addressSuffix(manufacturerPayload: manufacturerData))
        } else {
            return
        }

        if let status = CurtainStatus(serviceData: serviceData, manufacturerData: manufacturerData) {
            curtain.update(status)
        }
    }

    private func add(_ peripheral: CBPeripheral, central: CBCentralManager, suffix: String?)
        -> Curtain
    {
        let connection = CurtainConnection(central: central, peripheral: peripheral)
        connections[peripheral.identifier] = connection
        let name = suffix.map { String(localized: "Curtain \($0)") } ?? String(localized: "Curtain 3")
        let curtain = Curtain(id: peripheral.identifier, name: name, transport: connection)
        curtains.append(curtain)
        curtains.sort { $0.name < $1.name }
        return curtain
    }

    func centralManager(_ central: CBCentralManager, didConnect peripheral: CBPeripheral) {
        connections[peripheral.identifier]?.didConnect()
    }

    func centralManager(
        _ central: CBCentralManager, didFailToConnect peripheral: CBPeripheral,
        error: (any Error)?
    ) {
        connections[peripheral.identifier]?.didDisconnect()
    }

    func centralManager(
        _ central: CBCentralManager, didDisconnectPeripheral peripheral: CBPeripheral,
        error: (any Error)?
    ) {
        connections[peripheral.identifier]?.didDisconnect()
    }
}
