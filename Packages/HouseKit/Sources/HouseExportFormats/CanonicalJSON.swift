import Foundation

enum JSONValue: Sendable, Equatable {
    case null
    case bool(Bool)
    case number(Double)
    case string(String)
    case array([JSONValue])
    case object([String: JSONValue])
}

/// Serialises a value tree to pretty-printed JSON with sorted keys and at most four decimal
/// places, so that equal input always produces equal bytes.
enum CanonicalJSON {
    static func string(from value: JSONValue) -> String {
        var output = ""
        append(value, indent: 0, to: &output)
        return output
    }

    private static func append(_ value: JSONValue, indent: Int, to output: inout String) {
        switch value {
        case .null:
            output += "null"
        case .bool(let flag):
            output += flag ? "true" : "false"
        case .number(let number):
            output += numberText(number)
        case .string(let text):
            output += quoted(text)
        case .array(let items):
            appendArray(items, indent: indent, to: &output)
        case .object(let fields):
            appendObject(fields, indent: indent, to: &output)
        }
    }

    private static func appendArray(_ items: [JSONValue], indent: Int, to output: inout String) {
        guard !items.isEmpty else {
            output += "[]"
            return
        }
        if items.allSatisfy(isInline) {
            output += "["
            for (index, item) in items.enumerated() {
                if index > 0 {
                    output += ", "
                }
                append(item, indent: indent, to: &output)
            }
            output += "]"
            return
        }
        output += "[\n"
        for (index, item) in items.enumerated() {
            if index > 0 {
                output += ",\n"
            }
            output += padding(indent + 1)
            append(item, indent: indent + 1, to: &output)
        }
        output += "\n" + padding(indent) + "]"
    }

    private static func appendObject(
        _ fields: [String: JSONValue],
        indent: Int,
        to output: inout String
    ) {
        guard !fields.isEmpty else {
            output += "{}"
            return
        }
        output += "{\n"
        for (index, key) in fields.keys.sorted().enumerated() {
            guard let value = fields[key] else { continue }
            if index > 0 {
                output += ",\n"
            }
            output += padding(indent + 1) + quoted(key) + ": "
            append(value, indent: indent + 1, to: &output)
        }
        output += "\n" + padding(indent) + "}"
    }

    private static func isInline(_ value: JSONValue) -> Bool {
        switch value {
        case .null, .bool, .number, .string:
            return true
        case .array(let items):
            return items.allSatisfy { item in
                if case .array = item { return false }
                if case .object = item { return false }
                return true
            }
        case .object:
            return false
        }
    }

    private static func padding(_ indent: Int) -> String {
        String(repeating: "  ", count: indent)
    }

    private static func numberText(_ number: Double) -> String {
        guard number.isFinite else { return "0" }
        var text = String(format: "%.4f", locale: nil, number)
        while text.hasSuffix("0") {
            text.removeLast()
        }
        if text.hasSuffix(".") {
            text.removeLast()
        }
        return text == "-0" ? "0" : text
    }

    private static func quoted(_ text: String) -> String {
        var output = "\""
        for scalar in text.unicodeScalars {
            switch scalar {
            case "\"":
                output += "\\\""
            case "\\":
                output += "\\\\"
            case "\n":
                output += "\\n"
            case "\r":
                output += "\\r"
            case "\t":
                output += "\\t"
            default:
                if scalar.value < 0x20 {
                    output += String(format: "\\u%04x", scalar.value)
                } else {
                    output.unicodeScalars.append(scalar)
                }
            }
        }
        output += "\""
        return output
    }
}
