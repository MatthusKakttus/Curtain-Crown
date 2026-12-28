//
//  CurtainProtocol.swift
//  SwitchBot for WatchOS Watch App
//
//  The bytes a Curtain 3 understands, ported from pySwitchbot:
//  `devices/curtain.py`, `devices/base_cover.py` and `adv_parsers/curtain.py`.
//
//  Positions are 0 (closed) to 100 (open) everywhere in the app, as in Home
//  Assistant. The device counts the other way round, so they are flipped here
//  and nowhere else.
//

import Foundation

/// The motion modes of the SwitchBot app. `silent` needs firmware 1.1.
nonisolated enum CurtainSpeed: Int, CaseIterable, Sendable {
    case standard = 0x00
    case silent = 0x02
    case quietDrift = 0x01

    var code: UInt8 { UInt8(rawValue) }

    init?(code: UInt8) { self.init(rawValue: Int(code)) }
}

nonisolated enum CurtainCommand: Equatable, Sendable {
    case open
    case close
    case stop
    case move(to: Int)

    static let basicInfoRequest = Data([0x57, 0x02])

    private static let header: [UInt8] = [0x57, 0x0F, 0x45, 0x01]

    /// Every command has two spellings, and which one works depends on the
    /// firmware: both are sent, and one being accepted is a success.
    func packets(speed: CurtainSpeed) -> [Data] {
        switch self {
        case .open: Self.movePackets(to: 100, speed: speed)
        case .close: Self.movePackets(to: 0, speed: speed)
        case .move(let position): Self.movePackets(to: position, speed: speed)
        case .stop: [Data(Self.header + [0x00, 0x01]), Data(Self.header + [0x00, 0xFF])]
        }
    }

    private static func movePackets(to position: Int, speed: CurtainSpeed) -> [Data] {
        let devicePosition = UInt8(flipped(position))
        return [
            Data(header + [0x01, 0x01, devicePosition]),
            Data(header + [0x05, speed.code, devicePosition]),
        ]
    }

    static func isAccepted(_ reply: Data) -> Bool {
        reply.first == 0x01
    }
}

/// What a curtain says about itself, in an advertisement or when asked.
nonisolated struct CurtainStatus: Equatable, Sendable {
    var position: Int
    var isMoving: Bool
    /// Only known when asked: advertisements do not tell.
    var direction: CurtainDirection?
    var battery: Int?
    var isCalibrated: Bool?

    init(
        position: Int, isMoving: Bool, direction: CurtainDirection? = nil, battery: Int? = nil,
        isCalibrated: Bool? = nil
    ) {
        self.position = position
        self.isMoving = isMoving
        self.direction = direction
        self.battery = battery
        self.isCalibrated = isCalibrated
    }

    /// Reads an advertisement. `manufacturerData` excludes the company ID.
    init?(serviceData: Data?, manufacturerData: Data?) {
        let service = [UInt8](serviceData ?? Data())
        let manufacturer = [UInt8](manufacturerData ?? Data())

        let motion: UInt8
        if manufacturer.count >= 11 {
            motion = manufacturer[8]
        } else if service.count >= 6 {
            motion = service[3]
        } else {
            return nil
        }
        position = flipped(Int(motion & 0x7F))
        isMoving = motion & 0x80 != 0

        if manufacturer.count >= 13 {
            battery = Int(manufacturer[12] & 0x7F)
        } else if service.count >= 3 {
            battery = Int(service[2] & 0x7F)
        }
        if service.count >= 2 {
            isCalibrated = service[1] & 0x40 != 0
        }
    }

    /// Reads the reply to `CurtainCommand.basicInfoRequest`.
    init?(basicInfo: Data) {
        let bytes = [UInt8](basicInfo)
        guard bytes.count >= 8 else { return nil }
        battery = Int(bytes[1])
        isMoving = bytes[5] & 0b0100_0011 != 0
        switch bytes[5] & 0b0000_0011 {
        case 1: direction = .opening
        case 2: direction = .closing
        default: break
        }
        isCalibrated = bytes[5] & 0b0000_0100 != 0
        position = flipped(Int(bytes[6]))
    }
}

nonisolated enum CurtainAdvertisement {
    /// SwitchBot's company ID, 2409, as it is sent: little-endian.
    private static let companyID: [UInt8] = [0x69, 0x09]

    /// Whether the service data is a Curtain 3's: `{`, or `[` while pairing.
    static func isCurtain3(serviceData: Data?) -> Bool {
        guard let model = serviceData?.first.map({ $0 & 0x7F }) else { return false }
        return model == UInt8(ascii: "{") || model == UInt8(ascii: "[")
    }

    /// Core Bluetooth leaves the company ID in front of the manufacturer data.
    static func manufacturerPayload(_ data: Data?) -> Data? {
        guard let data, data.starts(with: companyID) else { return nil }
        return data.dropFirst(companyID.count)
    }

    /// The last four digits of the MAC address, which iOS and watchOS hide but
    /// the curtain advertises. They tell one curtain from another.
    static func addressSuffix(manufacturerPayload: Data?) -> String? {
        guard let payload = manufacturerPayload, payload.count >= 6 else { return nil }
        return payload.prefix(6).suffix(2).map { String(format: "%02X", $0) }.joined()
    }
}

/// Converts between the device's position (0 is open) and the app's.
nonisolated func flipped(_ position: Int) -> Int {
    100 - min(max(position, 0), 100)
}
