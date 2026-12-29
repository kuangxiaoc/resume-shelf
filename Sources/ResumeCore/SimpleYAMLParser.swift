import Foundation

struct SimpleYAMLParser {
    private struct Line {
        let indent: Int
        let text: String
        let number: Int
    }

    private var lines: [Line]
    private var index = 0

    init(_ source: String) throws {
        var parsedLines: [Line] = []
        for (offset, rawLine) in source.components(separatedBy: .newlines).enumerated() {
            let lineNumber = offset + 1
            if rawLine.trimmingCharacters(in: .whitespaces).isEmpty {
                continue
            }

            var indent = 0
            for character in rawLine {
                if character == " " {
                    indent += 1
                } else if character == "\t" {
                    throw ResumeError.invalidInput("YAML 第 \(lineNumber) 行不能用 Tab 缩进")
                } else {
                    break
                }
            }

            let content = String(rawLine.dropFirst(indent))
            let withoutComment = Self.stripComment(content)
                .trimmingCharacters(in: .whitespacesAndNewlines)
            if withoutComment.isEmpty ||
                withoutComment == "---" ||
                withoutComment == "..." {
                continue
            }
            parsedLines.append(Line(indent: indent, text: withoutComment, number: lineNumber))
        }
        lines = parsedLines
    }

    mutating func parse() throws -> JSONValue {
        guard let first = lines.first else {
            return .object([:])
        }
        guard first.indent == 0 else {
            throw error("顶层内容不能缩进", line: first)
        }
        let value = try parseNode(indent: 0)
        if index < lines.count {
            throw error("存在无法归入当前结构的内容", line: lines[index])
        }
        return value
    }

    private mutating func parseNode(indent: Int) throws -> JSONValue {
        let line = lines[index]
        if isSequenceItem(line.text) {
            return try parseSequence(indent: indent)
        }
        if Self.splitKeyValue(line.text) != nil {
            return try parseMapping(indent: indent)
        }
        index += 1
        return try Self.parseInline(line.text)
    }

    private mutating func parseMapping(indent: Int) throws -> JSONValue {
        var object: [String: JSONValue] = [:]
        while index < lines.count {
            let line = lines[index]
            if line.indent < indent {
                break
            }
            if line.indent > indent {
                throw error("映射缩进不一致", line: line)
            }
            if isSequenceItem(line.text) {
                break
            }
            guard let (key, valueText) = Self.splitKeyValue(line.text) else {
                throw error("需要 key: value 形式", line: line)
            }
            index += 1
            object[key] = try parseValue(valueText, parentIndent: indent)
        }
        return .object(object)
    }

    private mutating func parseSequence(indent: Int) throws -> JSONValue {
        var array: [JSONValue] = []
        while index < lines.count {
            let line = lines[index]
            if line.indent < indent {
                break
            }
            if line.indent > indent {
                throw error("序列项缩进不一致", line: line)
            }
            guard isSequenceItem(line.text) else {
                break
            }

            let dashContent = String(line.text.dropFirst())
            let leadingSpaces = dashContent.prefix(while: { $0 == " " }).count
            let rest = dashContent.trimmingCharacters(in: .whitespaces)
            let contentIndent = line.indent + 1 + leadingSpaces
            index += 1

            if rest.isEmpty {
                if index < lines.count && lines[index].indent > indent {
                    array.append(try parseNode(indent: lines[index].indent))
                } else {
                    array.append(.null)
                }
                continue
            }

            if let (key, valueText) = Self.splitKeyValue(rest) {
                var object: [String: JSONValue] = [:]
                object[key] = try parseValue(valueText, parentIndent: contentIndent)
                if index < lines.count,
                   lines[index].indent == contentIndent,
                   !isSequenceItem(lines[index].text) {
                    guard case .object(let continuation) = try parseMapping(indent: contentIndent) else {
                        throw error("序列项中的映射无法解析", line: line)
                    }
                    object.merge(continuation) { _, new in new }
                }
                array.append(.object(object))
            } else {
                array.append(try Self.parseInline(rest))
            }
        }
        return .array(array)
    }

    private mutating func parseValue(_ text: String, parentIndent: Int) throws -> JSONValue {
        if text.isEmpty {
            if index < lines.count && lines[index].indent > parentIndent {
                return try parseNode(indent: lines[index].indent)
            }
            return .null
        }
        if text == "|" || text == "|-" || text == ">" || text == ">-" {
            return try parseBlockScalar(parentIndent: parentIndent, folded: text.hasPrefix(">"))
        }
        return try Self.parseInline(text)
    }

    private mutating func parseBlockScalar(parentIndent: Int, folded: Bool) throws -> JSONValue {
        var block: [(indent: Int, text: String)] = []
        while index < lines.count, lines[index].indent > parentIndent {
            block.append((lines[index].indent, lines[index].text))
            index += 1
        }
        guard let minimumIndent = block.map(\.indent).min() else {
            return .string("")
        }
        let values = block.map { String(repeating: " ", count: $0.indent - minimumIndent) + $0.text }
        return .string(folded ? values.joined(separator: " ") : values.joined(separator: "\n"))
    }

    private func isSequenceItem(_ text: String) -> Bool {
        text == "-" || text.hasPrefix("- ")
    }

    private func error(_ message: String, line: Line) -> ResumeError {
        ResumeError.invalidInput("YAML 第 \(line.number) 行：\(message)")
    }

    private static func stripComment(_ text: String) -> String {
        var singleQuoted = false
        var doubleQuoted = false
        var escaped = false
        var previous: Character?
        var result = ""

        for character in text {
            if doubleQuoted && escaped {
                result.append(character)
                escaped = false
                previous = character
                continue
            }
            if doubleQuoted && character == "\\" {
                result.append(character)
                escaped = true
                previous = character
                continue
            }
            if character == "\"" && !singleQuoted {
                doubleQuoted.toggle()
                result.append(character)
                previous = character
                continue
            }
            if character == "'" && !doubleQuoted {
                singleQuoted.toggle()
                result.append(character)
                previous = character
                continue
            }
            if character == "#" && !singleQuoted && !doubleQuoted {
                if previous == nil || previous?.isWhitespace == true {
                    break
                }
            }
            result.append(character)
            previous = character
        }
        return result
    }

    private static func splitKeyValue(_ text: String) -> (String, String)? {
        var singleQuoted = false
        var doubleQuoted = false
        var escaped = false
        var depth = 0
        let characters = Array(text)

        for index in characters.indices {
            let character = characters[index]
            if doubleQuoted && escaped {
                escaped = false
                continue
            }
            if doubleQuoted && character == "\\" {
                escaped = true
                continue
            }
            if character == "\"" && !singleQuoted {
                doubleQuoted.toggle()
                continue
            }
            if character == "'" && !doubleQuoted {
                singleQuoted.toggle()
                continue
            }
            guard !singleQuoted, !doubleQuoted else { continue }

            if character == "[" || character == "{" {
                depth += 1
            } else if character == "]" || character == "}" {
                depth -= 1
            } else if character == ":", depth == 0 {
                let nextIndex = characters.index(after: index)
                if nextIndex == characters.endIndex || characters[nextIndex].isWhitespace {
                    let rawKey = String(characters[..<index])
                        .trimmingCharacters(in: .whitespaces)
                    guard !rawKey.isEmpty else { return nil }
                    let key = unquote(rawKey)
                    let start = characters.index(after: index)
                    let rawValue = String(characters[start...])
                        .trimmingCharacters(in: .whitespaces)
                    return (key, rawValue)
                }
            }
        }
        return nil
    }

    private static func parseInline(_ raw: String) throws -> JSONValue {
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.isEmpty { return .null }
        if text.hasPrefix("["), text.hasSuffix("]") {
            let inner = String(text.dropFirst().dropLast())
                .trimmingCharacters(in: .whitespacesAndNewlines)
            if inner.isEmpty { return .array([]) }
            let parts = splitTopLevel(inner, separator: ",")
            return .array(try parts.map(parseInline))
        }
        if text.hasPrefix("{"), text.hasSuffix("}") {
            let inner = String(text.dropFirst().dropLast())
                .trimmingCharacters(in: .whitespacesAndNewlines)
            if inner.isEmpty { return .object([:]) }
            var object: [String: JSONValue] = [:]
            for part in splitTopLevel(inner, separator: ",") {
                guard let (key, value) = splitKeyValue(part) else {
                    throw ResumeError.invalidInput("YAML 行内映射无法解析：\(part)")
                }
                object[key] = try parseInline(value)
            }
            return .object(object)
        }
        if text.hasPrefix("\""), text.hasSuffix("\""), text.count >= 2 {
            if let data = text.data(using: .utf8),
               let decoded = try? JSONDecoder().decode(String.self, from: data) {
                return .string(decoded)
            }
            return .string(unquote(text))
        }
        if text.hasPrefix("'"), text.hasSuffix("'"), text.count >= 2 {
            return .string(unquote(text))
        }

        if text == "null" || text == "~" { return .null }
        if text == "true" { return .bool(true) }
        if text == "false" { return .bool(false) }
        if text.range(
            of: #"^-?(?:0|[1-9][0-9]*)(?:\.[0-9]+)?$"#,
            options: .regularExpression
        ) != nil,
           let number = Double(text) {
            return .number(number)
        }
        return .string(text)
    }

    private static func splitTopLevel(_ text: String, separator: Character) -> [String] {
        var result: [String] = []
        var current = ""
        var singleQuoted = false
        var doubleQuoted = false
        var escaped = false
        var depth = 0

        for character in text {
            if doubleQuoted && escaped {
                current.append(character)
                escaped = false
                continue
            }
            if doubleQuoted && character == "\\" {
                current.append(character)
                escaped = true
                continue
            }
            if character == "\"" && !singleQuoted {
                doubleQuoted.toggle()
                current.append(character)
                continue
            }
            if character == "'" && !doubleQuoted {
                singleQuoted.toggle()
                current.append(character)
                continue
            }
            if !singleQuoted && !doubleQuoted {
                if character == "[" || character == "{" {
                    depth += 1
                } else if character == "]" || character == "}" {
                    depth -= 1
                } else if character == separator, depth == 0 {
                    result.append(current.trimmingCharacters(in: .whitespaces))
                    current = ""
                    continue
                }
            }
            current.append(character)
        }
        result.append(current.trimmingCharacters(in: .whitespaces))
        return result
    }

    private static func unquote(_ text: String) -> String {
        guard text.count >= 2 else { return text }
        if text.first == "'", text.last == "'" {
            return String(text.dropFirst().dropLast()).replacingOccurrences(of: "''", with: "'")
        }
        if text.first == "\"", text.last == "\"" {
            let inner = String(text.dropFirst().dropLast())
            return inner
                .replacingOccurrences(of: "\\\"", with: "\"")
                .replacingOccurrences(of: "\\n", with: "\n")
                .replacingOccurrences(of: "\\\\", with: "\\")
        }
        return text
    }
}
