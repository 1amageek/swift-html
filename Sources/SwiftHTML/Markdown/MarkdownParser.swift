/// Parses the portable article dialect without browser or platform dependencies.
enum MarkdownParser {
    typealias Block = Markdown.Block
    typealias Inline = Markdown.Inline

    static func blocks(in source: String) -> [Block] {
        let lines = source.split(omittingEmptySubsequences: false, whereSeparator: { $0.isNewline })
        var result: [Block] = []
        var index = 0
        while index < lines.count {
            let raw = lines[index]
            let line = trimmed(raw)
            index += 1
            if line.isEmpty { continue }
            if raw.hasPrefix("```") {
                let start = index
                while index < lines.count && !lines[index].hasPrefix("```") { index += 1 }
                let code = lines[start..<index].joined(separator: "\n")
                result.append(.codeBlock(code))
                if index < lines.count { index += 1 }
            } else if let level = heading(line) {
                result.append(.heading(level: level, content: inline(trimmed(line.dropFirst(level)))))
            } else if isRule(line) {
                result.append(.thematicBreak)
            } else if line.hasPrefix("> ") {
                var items = inline(line.dropFirst(2))
                while index < lines.count {
                    let next = trimmed(lines[index])
                    guard next.hasPrefix("> ") else { break }
                    items.append(.text(" "))
                    items += inline(next.dropFirst(2))
                    index += 1
                }
                result.append(.quote(items))
            } else if let item = listItem(line) {
                var items = [inline(item.body)]
                while index < lines.count {
                    let next = trimmed(lines[index])
                    guard !isRule(next), let value = listItem(next),
                          (value.start == nil) == (item.start == nil) else { break }
                    items.append(inline(value.body))
                    index += 1
                }
                if let start = item.start {
                    result.append(.orderedList(start: start, items: items))
                } else {
                    result.append(.unorderedList(items))
                }
            } else {
                var items = inline(line)
                while index < lines.count {
                    let next = trimmed(lines[index])
                    guard !next.isEmpty, !lines[index].hasPrefix("```"), heading(next) == nil,
                          !isRule(next), !next.hasPrefix("> "), listItem(next) == nil else { break }
                    items.append(lines[index - 1].hasSuffix("  ") ? .lineBreak : .text(" "))
                    items += inline(next)
                    index += 1
                }
                result.append(.paragraph(items))
            }
        }
        return result
    }

    private static func trimmed(_ line: Substring) -> Substring {
        var result = line.drop(while: { $0.isWhitespace })
        while result.last?.isWhitespace == true { result.removeLast() }
        return result
    }

    private static func heading(_ line: Substring) -> Int? {
        let hashes = line.prefix(while: { $0 == "#" })
        guard (1...6).contains(hashes.count), line[hashes.endIndex...].first == " " else { return nil }
        return hashes.count
    }

    private static func isRule(_ line: Substring) -> Bool {
        guard let first = line.first, first == "-" || first == "*" else { return false }
        var count = 0
        for character in line where !character.isWhitespace {
            guard character == first else { return false }
            count += 1
        }
        return count >= 3
    }

    private static func listItem(_ line: Substring) -> (start: Int?, body: Substring)? {
        if line.hasPrefix("- ") || line.hasPrefix("* ") { return (nil, line.dropFirst(2)) }
        let digits = line.prefix(while: { $0.isASCII && $0.isNumber })
        guard (1...9).contains(digits.count), line[digits.endIndex...].hasPrefix(". "),
              let start = Int(digits) else { return nil }
        return (start, line[digits.endIndex...].dropFirst(2))
    }

    /// Unmatched delimiters remain literal. Link labels cannot introduce further links.
    private static func inline(_ source: Substring, depth: Int = 0, links: Bool = true) -> [Inline] {
        guard depth < 16 else { return [.text(String(source))] }
        var nodes: [Inline] = []
        var rest = source
        var start = source.startIndex
        func appendText() {
            if start < rest.startIndex { nodes.append(.text(String(source[start..<rest.startIndex]))) }
        }
        while let character = rest.first {
            let image = character == "!" && rest.hasPrefix("![")
            if links && (image || character == "[") {
                let label = rest.dropFirst(image ? 2 : 1)
                if let end = label.firstIndex(where: { $0 == "[" || $0 == "]" }),
                   label[end...].hasPrefix("](") {
                    let url = label[end...].dropFirst(2)
                    if let close = url.firstIndex(where: { $0 == ")" || $0 == "[" }),
                       url[close] == ")", isWebAddress(url[..<close]) {
                        appendText()
                        let name = label[..<end]
                        let destination = String(url[..<close])
                        if image {
                            nodes.append(.image(MarkdownImage(source: destination, alt: String(name))))
                        } else {
                            let children = inline(name, depth: depth + 1, links: false)
                            nodes.append(.link(MarkdownLink(destination: destination, inlines: children, target: nil)))
                        }
                        rest = url[close...].dropFirst()
                        start = rest.startIndex
                        continue
                    }
                }
            } else if character == "`" || character == "*" {
                let strong = rest.hasPrefix("**")
                let content = rest.dropFirst(strong ? 2 : 1)
                if let end = content.firstIndex(of: character), end > content.startIndex,
                   !strong || content[end...].hasPrefix("**") {
                    appendText()
                    let value = content[..<end]
                    if character == "`" {
                        nodes.append(.code(String(value)))
                    } else {
                        let children = inline(value, depth: depth + 1, links: links)
                        nodes.append(strong ? .strong(children) : .emphasis(children))
                    }
                    rest = content[end...].dropFirst(strong ? 2 : 1)
                    start = rest.startIndex
                    continue
                }
            }
            rest.removeFirst()
        }
        appendText()
        return nodes
    }

    private static func isWebAddress(_ address: Substring) -> Bool {
        let prefix = address.prefix(8).lowercased()
        let host: Substring
        if prefix == "https://" { host = address.dropFirst(8) }
        else if prefix.hasPrefix("http://") { host = address.dropFirst(7) }
        else { return false }
        guard let first = host.first, first != "/", first != "?", first != "#" else { return false }
        return !host.utf8.contains { $0 <= 32 || $0 == 127 || $0 == 92 || $0 == 34 || $0 == 60 || $0 == 62 }
    }
}
