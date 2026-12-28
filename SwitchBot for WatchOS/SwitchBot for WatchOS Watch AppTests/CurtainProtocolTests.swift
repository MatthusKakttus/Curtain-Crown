//
//  CurtainProtocolTests.swift
//  SwitchBot for WatchOS Watch AppTests
//
//  The bytes, checked against the constants and test data of pySwitchbot.
//

import Foundation
import Testing
@testable import SwitchBot_for_WatchOS_Watch_App

func hex(_ data: [Data]) -> [String] {
    data.map { $0.map { String(format: "%02x", $0) }.joined() }
}

struct CurtainCommandTests {
    @Test func openAndClose() {
        #expect(hex(CurtainCommand.open.packets(speed: .standard)) == ["570f4501010100", "570f4501050000"])
        #expect(hex(CurtainCommand.close.packets(speed: .standard)) == ["570f4501010164", "570f4501050064"])
    }

    @Test(arguments: [(CurtainSpeed.standard, "00"), (.quietDrift, "01"), (.silent, "02")])
    func speeds(speed: CurtainSpeed, byte: String) {
        #expect(
            hex(CurtainCommand.open.packets(speed: speed))
                == ["570f4501010100", "570f450105\(byte)00"])
    }

    @Test func stop() {
        #expect(hex(CurtainCommand.stop.packets(speed: .standard)) == ["570f45010001", "570f450100ff"])
    }

    @Test(arguments: [(30, "46"), (0, "64"), (100, "00"), (-5, "64"), (140, "00")])
    func positionsAreFlippedAndClamped(position: Int, byte: String) {
        #expect(
            hex(CurtainCommand.move(to: position).packets(speed: .standard))
                == ["570f45010101\(byte)", "570f45010500\(byte)"])
    }

    @Test func onlyOneMeansAccepted() {
        #expect(CurtainCommand.isAccepted(Data([1])))
        #expect(!CurtainCommand.isAccepted(Data([7])))
        #expect(!CurtainCommand.isAccepted(Data()))
    }
}

struct CurtainAdvertisementTests {
    private let serviceData = Data([0x7B, 0xC0, 0x49, 0x00, 0x11, 0x04])
    private let manufacturerData = Data([
        0xAA, 0xBB, 0xCC, 0xDD, 0xEE, 0xFF, 0xF7, 0x07, 0x00, 0x11, 0x04, 0x00, 0x49,
    ])

    @Test func fullAdvertisement() {
        #expect(
            CurtainStatus(serviceData: serviceData, manufacturerData: manufacturerData)
                == CurtainStatus(position: 100, isMoving: false, battery: 73, isCalibrated: true))
    }

    @Test func withoutServiceDataTheCalibrationIsUnknown() {
        #expect(
            CurtainStatus(serviceData: nil, manufacturerData: manufacturerData)
                == CurtainStatus(position: 100, isMoving: false, battery: 73))
    }

    @Test func withoutManufacturerData() {
        let moving = Data([0x7B, 0x80, 0x49, 0x80 | 83, 0x11, 0x04])
        #expect(
            CurtainStatus(serviceData: moving, manufacturerData: nil)
                == CurtainStatus(position: 17, isMoving: true, battery: 73, isCalibrated: false))
    }

    @Test func truncatedDataIsIgnored() {
        #expect(CurtainStatus(serviceData: nil, manufacturerData: nil) == nil)
        #expect(
            CurtainStatus(serviceData: serviceData.prefix(5), manufacturerData: manufacturerData.prefix(10))
                == nil)
    }

    @Test func companyIDIsStripped() {
        let raw = Data([0x69, 0x09]) + manufacturerData
        let payload = CurtainAdvertisement.manufacturerPayload(raw)
        #expect(payload == manufacturerData)
        #expect(CurtainAdvertisement.addressSuffix(manufacturerPayload: payload) == "EEFF")
        #expect(CurtainStatus(serviceData: nil, manufacturerData: payload)?.battery == 73)
        #expect(CurtainAdvertisement.manufacturerPayload(Data([0x4C, 0x00, 0x01])) == nil)
    }

    @Test(arguments: [("{", true), ("[", true), ("c", false), ("H", false)])
    func onlyCurtain3IsRecognised(model: String, expected: Bool) {
        #expect(CurtainAdvertisement.isCurtain3(serviceData: Data(model.utf8)) == expected)
    }

    @Test func noServiceDataIsNotACurtain() {
        #expect(!CurtainAdvertisement.isCurtain3(serviceData: nil))
        #expect(!CurtainAdvertisement.isCurtain3(serviceData: Data()))
    }
}

struct CurtainBasicInfoTests {
    @Test func reply() {
        #expect(
            CurtainStatus(basicInfo: Data([0, 1, 10, 2, 255, 255, 50, 4]))
                == CurtainStatus(position: 50, isMoving: true, battery: 1, isCalibrated: true))
        #expect(
            CurtainStatus(basicInfo: Data([0, 1, 10, 2, 0, 0, 20, 4]))
                == CurtainStatus(position: 80, isMoving: false, battery: 1, isCalibrated: false))
    }

    @Test(arguments: [(UInt8(0x05), CurtainDirection.opening), (0x06, .closing), (0x04, nil)])
    func direction(flags: UInt8, expected: CurtainDirection?) {
        let status = CurtainStatus(basicInfo: Data([1, 45, 12, 1, 0x70, flags, 24, 5]))
        #expect(status?.direction == expected)
        #expect(status?.isMoving == (expected != nil))
    }

    @Test(arguments: [Data([7]), Data([0]), Data()])
    func errorsAreNotAStatus(reply: Data) {
        #expect(CurtainStatus(basicInfo: reply) == nil)
    }
}
