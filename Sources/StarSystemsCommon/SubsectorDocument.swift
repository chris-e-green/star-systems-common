import Foundation

// Persistence records deliberately exclude the orbital object graph.
struct SubsectorDocument: Codable {
    static let currentVersion = 1
    var formatVersion: Int
    var name: String
    var subsector: [PlanetRecord]

    enum CodingKeys: String, CodingKey {
        case formatVersion, name, subsector
    }

    init(name: String, planets: [Planet]) {
        formatVersion = Self.currentVersion
        self.name = name
        subsector = planets.map(PlanetRecord.init)
    }

    init(from decoder: Decoder) throws {
        let fields = try decoder.container(keyedBy: CodingKeys.self)
        if fields.contains(.formatVersion) {
            let version = try fields.decode(Int.self, forKey: .formatVersion)
            guard version == Self.currentVersion else {
                throw SubsectorImportError.unsupportedVersion(version)
            }
            name = try fields.decode(String.self, forKey: .name)
        } else {
            // Unversioned documents did not require a subsector name.
            name = try fields.decodeIfPresent(String.self, forKey: .name) ?? ""
        }
        formatVersion = Self.currentVersion
        subsector = try fields.decode([PlanetRecord].self, forKey: .subsector)
    }

    func encoded() throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return try encoder.encode(self)
    }

    static func decode(_ data: Data) throws -> SubsectorDocument {
        // Distinguish malformed syntax from a valid JSON document of the wrong shape.
        do {
            _ = try JSONSerialization.jsonObject(with: data, options: [.fragmentsAllowed])
        } catch {
            throw SubsectorImportError.invalidJSON(underlying: error)
        }
        do {
            return try JSONDecoder().decode(Self.self, from: data)
        } catch let error as SubsectorImportError {
            throw error
        } catch {
            throw SubsectorImportError.invalidStructure
        }
    }
}

struct PlanetRecord: Codable {
    struct Coordinates: Codable {
        var x: Int
        var y: Int
    }

    var name: String
    var coords: Coordinates
    var starport: String
    var size: String
    var atm: String
    var hyd: String
    var pop: String
    var gov: String
    var law: String
    var tech: String
    var naval: Bool
    var scout: Bool
    var gas: Bool
    var trade: String?
    var fac: String?

    enum CodingKeys: String, CodingKey {
        case name, coords, starport, size, atm, hyd, pop, gov, law, tech
        case naval, scout, gas, trade, fac
    }

    init(_ planet: Planet) {
        name = planet.name
        coords = Coordinates(x: planet.coordinateX, y: planet.coordinateY)
        starport = planet.starport
        size = planet.size
        atm = planet.atmosphere
        hyd = planet.hydrographics
        pop = planet.population
        gov = planet.government
        law = planet.lawLevel
        tech = planet.technologicalLevel
        naval = planet.bases.contains(.navalBase)
        scout = planet.bases.contains(.scoutBase)
        gas = planet.gasGiant
        trade = planet.shortTradeClassifications
        fac = planet.facilitiesStr
    }

    init(from decoder: Decoder) throws {
        let fields = try decoder.container(keyedBy: CodingKeys.self)
        let world = (decoder.codingPath.last?.intValue ?? 0) + 1
        func invalid(_ key: CodingKeys, _ expected: String) -> SubsectorImportError {
            .invalidField(world: world, field: key.rawValue, expected: expected)
        }
        func required<T: Decodable>(_ type: T.Type, _ key: CodingKeys,
                                    _ expected: String) throws -> T {
            do { return try fields.decode(type, forKey: key) }
            catch { throw invalid(key, expected) }
        }
        func hex(_ key: CodingKeys) throws -> String {
            let value = try required(String.self, key, "a hexadecimal digit")
            guard value.count == 1, Int(value, radix: 16) != nil else {
                throw invalid(key, "a hexadecimal digit")
            }
            return value
        }

        name = try required(String.self, .name, "a string")
        starport = try required(String.self, .starport, "a string")
        if let value = try? fields.decode(String.self, forKey: .size) {
            guard value == "S" || value == "R" ||
                  (value.count == 1 && Int(value, radix: 16) != nil) else {
                throw invalid(.size, "a hexadecimal digit, S or R")
            }
            size = value
        } else {
            let value = try required(Int.self, .size, "a size string or legacy integer")
            guard (-2...15).contains(value) else {
                throw invalid(.size, "a size string or legacy integer")
            }
            size = value == -2 ? "R" : value == -1 ? "S" : String(value, radix: 16, uppercase: true)
        }
        atm = try hex(.atm)
        hyd = try hex(.hyd)
        pop = try hex(.pop)
        gov = try hex(.gov)
        law = try hex(.law)
        tech = try hex(.tech)
        naval = try required(Bool.self, .naval, "a Boolean")
        scout = try required(Bool.self, .scout, "a Boolean")
        gas = try required(Bool.self, .gas, "a Boolean")
        coords = try required(Coordinates.self, .coords, "integer x (1...8) and y (1...10)")
        guard (1...8).contains(coords.x), (1...10).contains(coords.y) else {
            throw invalid(.coords, "integer x (1...8) and y (1...10)")
        }
        // These derived fields were optional and ignored by the original importer.
        trade = try? fields.decode(String.self, forKey: .trade)
        fac = try? fields.decode(String.self, forKey: .fac)
    }

    func makePlanet() -> Planet {
        let planet = Planet(starport: starport,
                            size: size == "R" ? -2 : size == "S" ? -1 : Int(size, radix: 16) ?? 0,
                            atmosphere: Int(atm, radix: 16) ?? 0,
                            hydrographics: Int(hyd, radix: 16) ?? 0,
                            population: Int(pop, radix: 16) ?? 0,
                            government: Int(gov, radix: 16) ?? 0,
                            lawLevel: Int(law, radix: 16) ?? 0,
                            techLevel: Int(tech, radix: 16) ?? 0,
                            navalBase: naval, scoutBase: scout, gasGiant: gas)
        planet.name = name
        planet.coordinateX = coords.x
        planet.coordinateY = coords.y
        return planet
    }
}
