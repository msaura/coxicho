import Foundation

/// Fast, offline cleanup of a raw transcript: drops hesitation sounds and stutters, fixes spacing and casing.
enum TextCleaner {
    private static let fillers = try! NSRegularExpression(
        pattern: #"(?i)(?<![\p{L}])(u+h+m*|h+m+|a+h+n+|ã+h+|e+h+m*|é+h+|hum+|er+m?)(?![\p{L}])[,.]?\s*"#
    )
    private static let stutter = try! NSRegularExpression(
        pattern: #"(?i)\b([\p{L}]+)(\s+\1\b)+"#
    )

    static func clean(_ raw: String) -> String {
        var text = raw
        text = replace(fillers, in: text, with: "")
        text = replace(stutter, in: text, with: "$1")
        text = text.replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
        text = text.replacingOccurrences(of: #"\s+([,.!?;:])"#, with: "$1", options: .regularExpression)
        text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if let first = text.first { text = first.uppercased() + text.dropFirst() }
        return text
    }

    private static func replace(_ regex: NSRegularExpression, in text: String, with template: String) -> String {
        regex.stringByReplacingMatches(in: text, range: NSRange(text.startIndex..., in: text), withTemplate: template)
    }
}
