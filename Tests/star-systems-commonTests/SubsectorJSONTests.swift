import Foundation
import XCTest
@testable import StarSystemsCommon

final class SubsectorJSONTests: XCTestCase {
    private func records(in subsector: Subsector) throws -> [[String: Any]] {
        let data = Data(subsector.json.utf8)
        let root = try XCTUnwrap(
            try JSONSerialization.jsonObject(with: data) as? [String: Any]
        )
        return try XCTUnwrap(root["subsector"] as? [[String: Any]])
    }

    func testEmptySubsectorExportsValidJSON() throws {
        let subsector = Subsector(density: 0)
        XCTAssertTrue(try records(in: subsector).isEmpty)
    }

    func testFullDensityExportsAllWorlds() throws {
        let subsector = Subsector(density: 6)
        let worlds = try records(in: subsector)
        XCTAssertEqual(worlds.count, 80)
        let coordinates = try worlds.map { world -> String in
            let coords = try XCTUnwrap(world["coords"] as? [String: Int])
            let x = try XCTUnwrap(coords["x"])
            let y = try XCTUnwrap(coords["y"])
            XCTAssertTrue((1...8).contains(x))
            XCTAssertTrue((1...10).contains(y))
            return "\(x),\(y)"
        }
        XCTAssertEqual(Set(coordinates).count, 80)
    }

    func testHexadecimalCharacteristicsAndEscapedName() throws {
        let planet = Planet(upp: "C57A655-B", scoutBase: true,
                            navalBase: false, gasGiant: true)
        planet.name = "Azeho \"Prime\" \\"
        planet.coordinateX = 1
        planet.coordinateY = 1
        let subsector = Subsector(density: 0)
        subsector.planets = [planet]

        let world = try XCTUnwrap(try records(in: subsector).first)
        XCTAssertEqual(world["name"] as? String, planet.name)
        XCTAssertEqual(world["starport"] as? String, "C")
        XCTAssertEqual(world["size"] as? String, "5")
        XCTAssertEqual(world["atm"] as? String, "7")
        XCTAssertEqual(world["hyd"] as? String, "A")
        XCTAssertEqual(world["pop"] as? String, "6")
        XCTAssertEqual(world["gov"] as? String, "5")
        XCTAssertEqual(world["law"] as? String, "5")
        XCTAssertEqual(world["tech"] as? String, "B")
        XCTAssertEqual(world["naval"] as? Bool, false)
        XCTAssertEqual(world["scout"] as? Bool, true)
        XCTAssertEqual(world["gas"] as? Bool, true)
    }

    func testImportPreservesBaseFlags() throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: directory,
                                                withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let file = directory.appendingPathComponent("subsector.json")
        let json = """
        {"subsector":[{"name":"Azeho","coords":{"x":1,"y":1},
        "starport":"C","size":"5","atm":"7","hyd":"A","pop":"6",
        "gov":"5","law":"5","tech":"B","naval":false,"scout":true,
        "gas":true,"trade":"Ni, Wa","fac":""}]}
        """
        try json.write(to: file, atomically: true, encoding: .utf8)
        let subsector = Subsector(jsonFilename: file.path)
        let planet = try XCTUnwrap(subsector.planets.first)
        XCTAssertEqual(subsector.planets.count, 1)
        XCTAssertEqual(planet.name, "Azeho")
        XCTAssertEqual(planet.coordinateX, 1)
        XCTAssertEqual(planet.coordinateY, 1)
        XCTAssertEqual(planet.hydrographics, "A")
        XCTAssertEqual(planet.technologicalLevel, "B")
        XCTAssertFalse(planet.bases.contains(.navalBase))
        XCTAssertTrue(planet.bases.contains(.scoutBase))
        XCTAssertTrue(planet.gasGiant)
    }

    func testFullSubsectorRoundTrip() throws {
        let original = Subsector(density: 6)
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: directory,
                                                withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let file = directory.appendingPathComponent("subsector.json")
        original.writeJson(file.path)
        let restored = Subsector(jsonFilename: file.path)
        XCTAssertEqual(original.planets.count, 80)
        XCTAssertEqual(restored.planets.count, original.planets.count)
        for (expected, actual) in zip(original.planets, restored.planets) {
            let context = "World at \(expected.coordinateX),\(expected.coordinateY)"
            XCTAssertEqual(actual.name, expected.name, context)
            XCTAssertEqual(actual.coordinateX, expected.coordinateX, context)
            XCTAssertEqual(actual.coordinateY, expected.coordinateY, context)
            XCTAssertEqual(actual.starport, expected.starport, context)
            XCTAssertEqual(actual.size, expected.size, context)
            XCTAssertEqual(actual.atmosphere, expected.atmosphere, context)
            XCTAssertEqual(actual.hydrographics, expected.hydrographics, context)
            XCTAssertEqual(actual.population, expected.population, context)
            XCTAssertEqual(actual.government, expected.government, context)
            XCTAssertEqual(actual.lawLevel, expected.lawLevel, context)
            XCTAssertEqual(actual.technologicalLevel, expected.technologicalLevel, context)
            XCTAssertEqual(actual.bases.contains(.navalBase),
                           expected.bases.contains(.navalBase), context)
            XCTAssertEqual(actual.bases.contains(.scoutBase),
                           expected.bases.contains(.scoutBase), context)
            XCTAssertEqual(actual.gasGiant, expected.gasGiant, context)
        }
    }

    private func withJSONFile(_ json: String, _ body: (String) throws -> Void) throws {
        let file = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString)
        try json.write(to: file, atomically: true, encoding: .utf8)
        defer { try? FileManager.default.removeItem(at: file) }
        try body(file.path)
    }

    func testMissingFileThrows() {
        let path = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString).path
        XCTAssertThrowsError(try Subsector(validatingJSONFile: path)) { error in
            guard case SubsectorImportError.unreadableFile = error else {
                return XCTFail("Unexpected error: \(error)")
            }
        }
    }

    func testMalformedJSONThrows() throws {
        try withJSONFile("{") { path in
            XCTAssertThrowsError(try Subsector(validatingJSONFile: path)) { error in
                guard case SubsectorImportError.invalidJSON = error else {
                    return XCTFail("Unexpected error: \(error)")
                }
            }
        }
    }

    func testMissingSubsectorArrayThrows() throws {
        try withJSONFile("{}") { path in
            XCTAssertThrowsError(try Subsector(validatingJSONFile: path)) { error in
                guard case SubsectorImportError.invalidStructure = error else {
                    return XCTFail("Unexpected error: \(error)")
                }
            }
        }
    }

    func testValidEmptyImport() throws {
        try withJSONFile("{\"subsector\":[]}") { path in
            XCTAssertTrue(try Subsector(validatingJSONFile: path).planets.isEmpty)
        }
    }

    func testInvalidWorldFieldsThrow() throws {
        let valid: [String: Any] = [
            "name": "Azeho", "starport": "C", "size": "5",
            "atm": "7", "hyd": "A", "pop": "6", "gov": "5",
            "law": "5", "tech": "B", "naval": false, "scout": true,
            "gas": true, "coords": ["x": 1, "y": 1]
        ]
        let invalidValues: [(String, Any?)] = [
            ("name", nil), ("tech", 11), ("hyd", "Z"),
            ("naval", 1), ("gas", nil), ("size", true),
            ("coords", ["x": 9, "y": 1]),
            ("coords", ["x": true, "y": 1] as [String: Any]),
            ("coords", ["x": 1])
        ]
        for (field, value) in invalidValues {
            var invalid = valid
            invalid[field] = value
            let data = try JSONSerialization.data(withJSONObject: ["subsector": [valid, invalid]])
            try withJSONFile(String(decoding: data, as: UTF8.self)) { path in
                XCTAssertThrowsError(try Subsector(validatingJSONFile: path)) { error in
                    guard case let SubsectorImportError.invalidField(world, actual, _) = error else {
                        return XCTFail("Unexpected error: \(error)")
                    }
                    XCTAssertEqual(world, 2)
                    XCTAssertEqual(actual, field)
                }
            }
        }
    }

    func testLegacyIntegerSizesDecode() throws {
        for (size, expected) in [(-2, "R"), (-1, "S"), (5, "5"), (10, "A")] {
            let world: [String: Any] = [
                "name": "Legacy", "starport": "C", "size": size,
                "atm": "7", "hyd": "A", "pop": "6", "gov": "5",
                "law": "5", "tech": "B", "naval": true, "scout": false,
                "gas": false, "coords": ["x": 1, "y": 1]
            ]
            let data = try JSONSerialization.data(withJSONObject: ["subsector": [world]])
            try withJSONFile(String(decoding: data, as: UTF8.self)) { path in
                let imported = try Subsector(validatingJSONFile: path)
                let planet = try XCTUnwrap(imported.planets.first)
                XCTAssertEqual(planet.size, expected)
                XCTAssertTrue(planet.bases.contains(.navalBase))
                XCTAssertFalse(planet.bases.contains(.scoutBase))
                XCTAssertFalse(planet.gasGiant)
                let exported = try XCTUnwrap(try records(in: imported).first)
                XCTAssertEqual(exported["size"] as? String, expected)
            }
        }
    }

    func testCodablePreservesExportedFieldNames() throws {
        let original = Subsector(density: 6)
        let world = try XCTUnwrap(try records(in: original).first)
        XCTAssertEqual(Set(world.keys), Set([
            "name", "coords", "starport", "size", "atm", "hyd", "pop",
            "gov", "law", "tech", "naval", "scout", "gas", "trade", "fac"
        ]))
    }

    func testVersionOneExportMetadata() throws {
        let original = Subsector(density: 0)
        original.name = "Regina"
        let root = try XCTUnwrap(
            try JSONSerialization.jsonObject(with: Data(original.json.utf8)) as? [String: Any]
        )
        XCTAssertEqual(root["formatVersion"] as? Int, 1)
        XCTAssertEqual(root["name"] as? String, "Regina")
    }

    func testSubsectorNameRoundTrip() throws {
        let original = Subsector(density: 6)
        original.name = "Regina \"Prime\" — Étoile"
        try withJSONFile("") { path in
            original.writeJson(path)
            let restored = try Subsector(validatingJSONFile: path)
            XCTAssertEqual(restored.name, original.name)
            XCTAssertEqual(restored.planets.count, 80)
            XCTAssertEqual(Subsector(jsonFilename: path).name, original.name)
        }
    }

    func testUnversionedDocumentUpgradesOnExport() throws {
        try withJSONFile("{\"subsector\":[]}") { path in
            let restored = try Subsector(validatingJSONFile: path)
            XCTAssertEqual(restored.name, "")
            let root = try XCTUnwrap(
                try JSONSerialization.jsonObject(with: Data(restored.json.utf8)) as? [String: Any]
            )
            XCTAssertEqual(root["formatVersion"] as? Int, 1)
            XCTAssertEqual(root["name"] as? String, "")
        }
    }

    func testUnsupportedDocumentVersionsThrow() throws {
        for version in [-1, 0, 2, 99] {
            try withJSONFile("{\"formatVersion\":\(version)}") { path in
                XCTAssertThrowsError(try Subsector(validatingJSONFile: path)) { error in
                    guard case let SubsectorImportError.unsupportedVersion(actual) = error else {
                        return XCTFail("Unexpected error: \(error)")
                    }
                    XCTAssertEqual(actual, version)
                }
            }
        }
    }

    func testInvalidVersionOneMetadataThrows() throws {
        for json in [
            "{\"formatVersion\":null,\"name\":\"Regina\",\"subsector\":[]}",
            "{\"formatVersion\":\"1\",\"name\":\"Regina\",\"subsector\":[]}",
            "{\"formatVersion\":true,\"name\":\"Regina\",\"subsector\":[]}",
            "{\"formatVersion\":1,\"subsector\":[]}",
            "{\"formatVersion\":1,\"name\":42,\"subsector\":[]}"
        ] {
            try withJSONFile(json) { path in
                XCTAssertThrowsError(try Subsector(validatingJSONFile: path)) { error in
                    guard case SubsectorImportError.invalidStructure = error else {
                        return XCTFail("Unexpected error: \(error)")
                    }
                }
            }
        }
    }
}
