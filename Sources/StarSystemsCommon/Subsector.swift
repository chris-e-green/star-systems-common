//
//  Subsector.swift
//  StarSystems
//
//  Created by Christopher Green on 3/06/2016.
//  Copyright © 2016 Christopher Green. All rights reserved.
//
//  The Traveller game in all forms is owned by Far Future Enterprises.
//  Copyright 1977 - 2008 Far Future Enterprises.
//

import Foundation
import CoreFoundation

public enum SubsectorImportError: LocalizedError {
    case unreadableFile(path: String, underlying: Error)
    case invalidJSON(underlying: Error)
    case invalidStructure
    case invalidField(world: Int, field: String, expected: String)

    public var errorDescription: String? {
        switch self {
        case let .unreadableFile(path, underlying):
            return "Cannot read \(path): \(underlying.localizedDescription)"
        case let .invalidJSON(underlying):
            return "Invalid JSON: \(underlying.localizedDescription)"
        case .invalidStructure:
            return "Expected a subsector array of world objects."
        case let .invalidField(world, field, expected):
            return "World \(world): field \(field) must be \(expected)."
        }
    }
}

public class Subsector: CustomStringConvertible {
    var planets = [Planet]()
    var starSystems = [StarSystem]()
    var name: String = ""

    public var description: String {
        var result: String = ""
        result += "Subsector name: \(name)\n"

        if starSystems.count > 0 {
            for starSystem in starSystems {
                result += "\(starSystem)\n"
            }
        } else {
            for planet in planets {
                result += "\(planet)\n"
            }
        }
        return result
    }

    var xml: String {
        var xmlTemp: String = "<?xml version=\"1.0\" encoding=\"UTF-8\"?>\n"
        xmlTemp += "<\(JsonLabels.subsector)>\n"
        xmlTemp += "<\(JsonLabels.name)>\n"
        xmlTemp += name
        xmlTemp += "</\(JsonLabels.name)>\n"
        for planet in planets {
            xmlTemp += planet.xml
        }
        xmlTemp += "</\(JsonLabels.subsector)>\n"
        return xmlTemp
    }
    
    var json: String {
        let records: [[String: Any]] = planets.map { planet in
            [
                JsonLabels.name.rawValue: planet.name,
                JsonLabels.coords.rawValue: ["x": planet.coordinateX, "y": planet.coordinateY],
                JsonLabels.starport.rawValue: planet.starport,
                JsonLabels.size.rawValue: planet.size,
                JsonLabels.atm.rawValue: planet.atmosphere,
                JsonLabels.hyd.rawValue: planet.hydrographics,
                JsonLabels.pop.rawValue: planet.population,
                JsonLabels.gov.rawValue: planet.government,
                JsonLabels.law.rawValue: planet.lawLevel,
                JsonLabels.tech.rawValue: planet.technologicalLevel,
                JsonLabels.naval.rawValue: planet.bases.contains(.navalBase),
                JsonLabels.scout.rawValue: planet.bases.contains(.scoutBase),
                JsonLabels.gas.rawValue: planet.gasGiant,
                JsonLabels.trade.rawValue: planet.shortTradeClassifications,
                JsonLabels.fac.rawValue: planet.facilitiesStr
            ]
        }
        // All values above are JSON-compatible Foundation types.
        let data = try! JSONSerialization.data(
            withJSONObject: [JsonLabels.subsector.rawValue: records],
            options: [.prettyPrinted, .sortedKeys]
        )
        return String(decoding: data, as: UTF8.self)
    }
    var json2: String {
        var jsonText: String = "{\n\"\(JsonLabels.subsector)\": [\n"
        for (starSystemIndex, starSystem) in starSystems.enumerated() {
            jsonText += starSystem.json
            if starSystemIndex < starSystems.count - 1 {
                jsonText += ",\n"
            } else {
                jsonText += "\n"
            }
        }
        jsonText += "]\n}\n"
        return jsonText
    }
    
    public func generatePdf(_ filename: String, starSysPrint: Bool = false) {
        let pdf: Pdf = Pdf()
        pdf.start()
        if starSysPrint {
            for starSystem in starSystems {
                pdf.display(starSystem)
            }
        } else {
            for planet in planets {
                pdf.display(planet)
            }
        }
        pdf.end()
        do {
            let expandedFilename = NSString(string: filename).expandingTildeInPath
            print("Writing PDF to \(expandedFilename)")
            try pdf.pdfContent.write(toFile: expandedFilename, atomically: true, encoding: String.Encoding.utf8)
        } catch {
            print("EXCEPTION: \(error) writing \(pdf.pdfContent)")
        }
    }
    
    public func populateStarSystems() {
        for planet in planets {
            let starSystem = StarSystem(newWorld: planet)
            starSystem.subsectorName = name
            starSystems.append(starSystem)
        }
    }
    
    public func serialize(_ filename: String) {
        do {
            let expandedFilename = NSString(string: filename).expandingTildeInPath
            print("Writing XML to \(expandedFilename)")
            try xml.write(toFile: expandedFilename, atomically: true, encoding: String.Encoding.utf8)
        } catch {
            print("EXCEPTION: \(error) writing XML file.")
        }
    }
    
    public func writeJson(_ filename: String) {
        do {
            let expandedFilename = NSString(string: filename).expandingTildeInPath
            print("Writing JSON to \(expandedFilename)")
            try json.write(toFile: expandedFilename, atomically: true, encoding: String.Encoding.utf8)
        } catch {
            print("EXCEPTION: \(error) writing JSON file.")
        }
        
    }
    public func writeJson2(_ filename: String) {
        do {
            let expandedFilename = NSString(string: filename).expandingTildeInPath
            print("Writing JSON to \(expandedFilename)")
            try json2.write(toFile: expandedFilename, atomically: true, encoding: String.Encoding.utf8)
        } catch {
            print("EXCEPTION: \(error) writing JSON file.")
        }
        
    }
    public init(xml: String) {
        let parser = XMLParser(stream: InputStream(fileAtPath: xml)!)
        parser.parse()
    }
    
    public init(validatingJSONFile filename: String) throws {
        let path = NSString(string: filename).expandingTildeInPath
        let data: Data
        do {
            data = try Data(contentsOf: URL(fileURLWithPath: path))
        } catch {
            throw SubsectorImportError.unreadableFile(path: path, underlying: error)
        }
        let object: Any
        do {
            object = try JSONSerialization.jsonObject(with: data)
        } catch {
            throw SubsectorImportError.invalidJSON(underlying: error)
        }
        guard let root = object as? [String: Any],
              let worlds = root[JsonLabels.subsector.rawValue] as? [[String: Any]] else {
            throw SubsectorImportError.invalidStructure
        }
        var restored: [Planet] = []
        for (index, world) in worlds.enumerated() {
            func invalid(_ field: String, _ expected: String) -> SubsectorImportError {
                .invalidField(world: index + 1, field: field, expected: expected)
            }
            func integer(_ value: Any?) -> Int? {
                guard let number = value as? NSNumber,
                      CFGetTypeID(number) != CFBooleanGetTypeID() else { return nil }
                return number as? Int
            }
            for field in ["name", "starport"] {
                guard world[field] is String else { throw invalid(field, "a string") }
            }
            for field in ["atm", "hyd", "pop", "gov", "law", "tech"] {
                guard let value = world[field] as? String,
                      value.count == 1, Int(value, radix: 16) != nil else {
                    throw invalid(field, "a hexadecimal digit")
                }
            }
            if let size = world["size"] as? String {
                guard size == "S" || size == "R" ||
                      (size.count == 1 && Int(size, radix: 16) != nil) else {
                    throw invalid("size", "a hexadecimal digit, S or R")
                }
            } else {
                guard let size = integer(world["size"]), (-2...15).contains(size) else {
                    throw invalid("size", "a size string or legacy integer")
                }
            }
            for field in ["naval", "scout", "gas"] {
                guard let value = world[field] as? NSNumber,
                      CFGetTypeID(value) == CFBooleanGetTypeID() else {
                    throw invalid(field, "a Boolean")
                }
            }
            guard let coords = world["coords"] as? [String: Any],
                  let x = integer(coords["x"]), (1...8).contains(x),
                  let y = integer(coords["y"]), (1...10).contains(y) else {
                throw invalid("coords", "integer x (1...8) and y (1...10)")
            }
            var normalized = world
            normalized["coords"] = ["x": x, "y": y]
            restored.append(Planet(fromJSON: normalized as [String: AnyObject]))
        }
        planets = restored
    }

    public init(jsonFilename: String) {
        do {
            let imported = try Subsector(validatingJSONFile: jsonFilename)
            planets = imported.planets
        } catch {
            print("Error parsing JSON data \(error.localizedDescription)")
        }
    }

    public init(density: Int, withStarSystems: Bool = false) {
        let die: Dice = Dice(sides: 6)

        for xCoord in 1...8 {
            for yCoord in 1...10 {
                if die.roll() <= density {
                    let planet = Planet(coordX: xCoord, coordY: yCoord)
                    planets.append(planet)
                }
            }
        }
        name = String(describing: Name(maxLength: 8))
        if withStarSystems { populateStarSystems()}
    }
}
