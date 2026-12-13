import Foundation

struct SVGElement: Sendable {
    var name: String
    var attributes: [String: String]

    func text(_ key: String) -> String? {
        attributes[key]
    }

    func number(_ key: String) -> Double? {
        attributes[key].flatMap { Double($0) }
    }
}

enum SVGText {
    private static let tagPattern = expression("<([A-Za-z]+)([^>]*)>")
    private static let attributePattern = expression("([A-Za-z0-9:_-]+)=\"([^\"]*)\"")

    static func elements(in svg: String) -> [SVGElement] {
        tagPattern.matches(in: svg, range: NSRange(svg.startIndex..., in: svg)).compactMap { match in
            guard let name = capture(1, of: match, in: svg) else { return nil }
            return SVGElement(name: name, attributes: attributes(in: capture(2, of: match, in: svg) ?? ""))
        }
    }

    static func elements(in svg: String, named name: String, class className: String) -> [SVGElement] {
        elements(in: svg).filter { $0.name == name && $0.text("class") == className }
    }

    static func element(in svg: String, named name: String) -> SVGElement? {
        elements(in: svg).first { $0.name == name }
    }

    private static func expression(_ pattern: String) -> NSRegularExpression {
        guard let expression = try? NSRegularExpression(pattern: pattern) else {
            fatalError("invalid regular expression: " + pattern)
        }
        return expression
    }

    private static func attributes(in body: String) -> [String: String] {
        var found: [String: String] = [:]
        for match in attributePattern.matches(in: body, range: NSRange(body.startIndex..., in: body)) {
            guard let key = capture(1, of: match, in: body), let value = capture(2, of: match, in: body) else {
                continue
            }
            found[key] = value
        }
        return found
    }

    private static func capture(_ group: Int, of match: NSTextCheckingResult, in text: String) -> String? {
        guard let range = Range(match.range(at: group), in: text) else { return nil }
        return String(text[range])
    }
}

struct DXFEntity: Sendable {
    var type: String
    var codes: [(code: Int, value: String)]

    func value(_ code: Int) -> String? {
        codes.first { $0.code == code }?.value
    }

    func number(_ code: Int) -> Double? {
        value(code).flatMap { Double($0) }
    }
}

enum DXFText {
    static func pairs(in text: String) -> [(code: Int, value: String)] {
        var lines = text.components(separatedBy: "\n")
        while let last = lines.last, last.trimmingCharacters(in: .whitespaces).isEmpty {
            lines.removeLast()
        }
        var found: [(code: Int, value: String)] = []
        var index = 0
        while index + 1 < lines.count {
            let codeText = lines[index].trimmingCharacters(in: .whitespaces)
            let value = lines[index + 1].trimmingCharacters(in: .whitespaces)
            if let code = Int(codeText) {
                found.append((code, value))
            }
            index += 2
        }
        return found
    }

    static func entities(in text: String) -> [DXFEntity] {
        let pairs = pairs(in: text)
        var entities: [DXFEntity] = []
        var section: String?
        var index = 0
        while index < pairs.count {
            let pair = pairs[index]
            guard pair.code == 0 else {
                index += 1
                continue
            }
            switch pair.value {
            case "SECTION":
                section = index + 1 < pairs.count && pairs[index + 1].code == 2 ? pairs[index + 1].value : nil
                index += 2
            case "ENDSEC":
                section = nil
                index += 1
            default:
                guard section == "ENTITIES" else {
                    index += 1
                    continue
                }
                var codes: [(code: Int, value: String)] = []
                var cursor = index + 1
                while cursor < pairs.count && pairs[cursor].code != 0 {
                    codes.append(pairs[cursor])
                    cursor += 1
                }
                entities.append(DXFEntity(type: pair.value, codes: codes))
                index = cursor
            }
        }
        return entities
    }

    static func layerNames(in text: String) -> [String] {
        let pairs = pairs(in: text)
        var names: [String] = []
        var inLayerTable = false
        var expectsName = false
        var index = 0
        while index < pairs.count {
            let pair = pairs[index]
            if pair.code == 0 {
                switch pair.value {
                case "TABLE":
                    inLayerTable = index + 1 < pairs.count
                        && pairs[index + 1].code == 2
                        && pairs[index + 1].value == "LAYER"
                    expectsName = false
                    index += 2
                    continue
                case "ENDTAB":
                    inLayerTable = false
                    expectsName = false
                case "LAYER":
                    expectsName = inLayerTable
                default:
                    expectsName = false
                }
            } else if pair.code == 2 && expectsName {
                names.append(pair.value)
                expectsName = false
            }
            index += 1
        }
        return names
    }
}

struct OBJVertex: Sendable, Equatable {
    var xValue: Double
    var yValue: Double
    var zValue: Double
}

struct OBJModel: Sendable {
    var vertices: [OBJVertex]
    var objects: [(name: String, faces: [[OBJVertex]])]

    func faces(ofObject name: String) -> [[OBJVertex]] {
        objects.filter { $0.name == name }.flatMap(\.faces)
    }
}

enum OBJText {
    static func parse(_ text: String) -> OBJModel {
        var vertices: [OBJVertex] = []
        var objects: [(name: String, faces: [[OBJVertex]])] = []
        for line in text.components(separatedBy: .newlines) {
            let parts = line.split(separator: " ", omittingEmptySubsequences: true).map(String.init)
            guard let keyword = parts.first else { continue }
            switch keyword {
            case "v":
                guard parts.count >= 4,
                    let xValue = Double(parts[1]),
                    let yValue = Double(parts[2]),
                    let zValue = Double(parts[3])
                else { continue }
                vertices.append(OBJVertex(xValue: xValue, yValue: yValue, zValue: zValue))
            case "o", "g":
                objects.append((parts.count > 1 ? parts[1] : "", []))
            case "f":
                guard !objects.isEmpty else { continue }
                let face = parts.dropFirst().compactMap { token -> OBJVertex? in
                    let indexText = token.split(separator: "/").first.map(String.init) ?? token
                    guard let index = Int(indexText), index >= 1, index <= vertices.count else {
                        return nil
                    }
                    return vertices[index - 1]
                }
                objects[objects.count - 1].faces.append(face)
            default:
                continue
            }
        }
        return OBJModel(vertices: vertices, objects: objects)
    }
}
