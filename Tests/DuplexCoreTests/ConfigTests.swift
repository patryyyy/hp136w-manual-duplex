import XCTest
@testable import DuplexCore

final class ConfigTests: XCTestCase {
    func testDecodesLegacyConfigWithoutHandoff() throws {
        let json = """
        {
          "backOrder" : "desc",
          "blankSide" : "leading",
          "calibrated" : true,
          "calibratedAt" : "2026-11-14T17:37:43Z",
          "flip" : "long",
          "media" : "A4",
          "offsetX" : 0,
          "offsetY" : 0,
          "printerModel" : "HP Laser MFP 136w",
          "queue" : "HP136wHighQuality",
          "rotation" : 180
        }
        """
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let config = try decoder.decode(DuplexConfig.self, from: Data(json.utf8))
        XCTAssertEqual(config.handoff, .printerButton)
        XCTAssertEqual(config.queue, "HP136wHighQuality")
        XCTAssertEqual(config.rotation, 180)
        XCTAssertTrue(config.calibrated)
    }

    func testHandoffRoundTrip() throws {
        var config = DuplexConfig.default
        config.handoff = .printerButton

        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        let data = try encoder.encode(config)

        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let decoded = try decoder.decode(DuplexConfig.self, from: data)
        XCTAssertEqual(decoded.handoff, .printerButton)
    }
}
