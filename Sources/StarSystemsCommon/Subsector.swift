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

public enum SubsectorImportError: LocalizedError {
    case unreadableFile(path: String, underlying: Error)
    case invalidJSON(underlying: Error)
    case invalidStructure
    case unsupportedVersion(Int)
    case invalidField(world: Int, field: String, expected: String)

    public var errorDescription: String? {
        switch self {
        case let .unreadableFile(path, underlying):
            return "Cannot read \(path): \(underlying.localizedDescription)"
        case let .invalidJSON(underlying):
            return "Invalid JSON: \(underlying.localizedDescription)"
        case let .unsupportedVersion(version):
            return "Unsupported subsector format version \(version)."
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
        do {
            return String(decoding: try SubsectorDocument(name: name, planets: planets).encoded(), as: UTF8.self)
        } catch {
            // Preserve the legacy non-throwing representation.
            preconditionFailure("Cannot encode subsector: \(error)")
        }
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
            // Preserve existing systems, comparing object identity rather than UWP.
            guard !starSystems.contains(where: { $0.mainWorld === planet }) else {
                continue
            }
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
            try SubsectorDocument(name: name, planets: planets).encoded().write(
                to: URL(fileURLWithPath: expandedFilename), options: .atomic
            )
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
        let document = try SubsectorDocument.decode(data)
        name = document.name
        planets = document.subsector.map { $0.makePlanet() }
    }

    public init(jsonFilename: String) {
        do {
            let imported = try Subsector(validatingJSONFile: jsonFilename)
            name = imported.name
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
