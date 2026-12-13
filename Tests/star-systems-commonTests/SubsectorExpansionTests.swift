import Foundation
import XCTest
@testable import StarSystemsCommon

final class SubsectorExpansionTests: XCTestCase {
    private func fixture() -> Subsector {
        let subsector = Subsector(density: 0)
        subsector.name = "Regina"
        let world = Planet(upp: "C57A655-B", scoutBase: true,
                           navalBase: false, gasGiant: true)
        world.name = "Azeho"
        world.coordinateX = 3
        world.coordinateY = 5
        subsector.planets = [world]
        return subsector
    }

    func testExpansionPreservesSubsectorWorldMetadata() throws {
        let subsector = fixture()
        let original = try XCTUnwrap(subsector.planets.first)
        let uwp = original.uwp

        subsector.populateStarSystems()

        XCTAssertEqual(subsector.starSystems.count, 1)
        let system = try XCTUnwrap(subsector.starSystems.first)
        XCTAssertEqual(system.coordinateX, 3)
        XCTAssertEqual(system.coordinateY, 5)
        XCTAssertTrue(system.gasGiants)
        XCTAssertEqual(system.subsectorName, "Regina")

        let world = try XCTUnwrap(subsector.planets.first)
        XCTAssertTrue(world === original)
        XCTAssertEqual(world.coordinateX, 3)
        XCTAssertEqual(world.coordinateY, 5)
        XCTAssertTrue(world.gasGiant)
        XCTAssertEqual(world.name, "Azeho")
        XCTAssertEqual(world.uwp, uwp)
    }

    func testRepeatedExpansionPreservesExistingSystem() throws {
        let subsector = fixture()
        subsector.populateStarSystems()
        let original = try XCTUnwrap(subsector.starSystems.first)

        subsector.populateStarSystems()

        XCTAssertEqual(subsector.starSystems.count, 1)
        XCTAssertTrue(subsector.starSystems.first === original)
    }

    func testExpandedSubsectorCanStillRoundTripBasicJSON() throws {
        let subsector = fixture()
        subsector.populateStarSystems()

        let file = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: file) }
        subsector.writeJson(file.path)

        let restored = try Subsector(validatingJSONFile: file.path)
        XCTAssertEqual(restored.name, "Regina")
        XCTAssertEqual(restored.planets.count, 1)
        let world = try XCTUnwrap(restored.planets.first)
        XCTAssertEqual(world.coordinateX, 3)
        XCTAssertEqual(world.coordinateY, 5)
        XCTAssertTrue(world.gasGiant)
    }

    func testEmptySubsectorExpansionRemainsEmpty() {
        let subsector = Subsector(density: 0)
        subsector.populateStarSystems()
        subsector.populateStarSystems()
        XCTAssertTrue(subsector.starSystems.isEmpty)
        XCTAssertTrue(subsector.planets.isEmpty)
    }
}
