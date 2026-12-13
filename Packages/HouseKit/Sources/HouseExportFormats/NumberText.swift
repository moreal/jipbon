import Foundation

/// Number text shared by the writers: at most the given decimals, no trailing zeros, no exponent.
enum NumberText {
    static func text(_ value: Double, decimals: Int = 4) -> String {
        guard value.isFinite else { return "0" }
        var text = String(format: "%.\(decimals)f", locale: nil, value)
        while text.hasSuffix("0") {
            text.removeLast()
        }
        if text.hasSuffix(".") {
            text.removeLast()
        }
        return text == "-0" ? "0" : text
    }
}

