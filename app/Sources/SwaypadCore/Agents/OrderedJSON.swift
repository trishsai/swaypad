import Foundation

/// JSON that remembers key order and the exact text of every value, so rewriting someone's config
/// changes only what was meant to change.
indirect enum JSONNode: Equatable {
    case object([Member])
    case array([JSONNode])
    /// A string, number, true, false or null exactly as it was written.
    case raw(String)

    struct Member: Equatable { var key: String; var rawKey: String; var value: JSONNode }

    /// nil unless the data is valid JSON.
    init?(_ data: Data) {
        guard (try? JSONSerialization.jsonObject(with: data, options: .fragmentsAllowed)) != nil,
              let text = String(data: data, encoding: .utf8) else { return nil }
        var scalars = Substring(text.hasPrefix("\u{FEFF}") ? String(text.dropFirst()) : text).unicodeScalars[...]
        guard let node = JSONNode.read(&scalars, depth: 0) else { return nil }
        JSONNode.skip(&scalars)
        guard scalars.isEmpty else { return nil }
        self = node
    }

    static func string(_ s: String) -> JSONNode { .raw(quoted(s)) }
    static func object(_ pairs: [(String, JSONNode)]) -> JSONNode { .object(pairs.map { Member(key: $0.0, rawKey: quoted($0.0), value: $0.1) }) }

    private static func quoted(_ s: String) -> String {
        let data = (try? JSONSerialization.data(withJSONObject: s, options: [.fragmentsAllowed, .withoutEscapingSlashes])) ?? Data("\"\"".utf8)
        return String(decoding: data, as: UTF8.self)
    }

    var stringValue: String? {
        guard case .raw(let r) = self, r.hasPrefix("\"") else { return nil }
        return (try? JSONSerialization.jsonObject(with: Data(r.utf8), options: .fragmentsAllowed)) as? String
    }

    subscript(_ key: String) -> JSONNode? {
        get { if case .object(let m) = self { return m.last { $0.key == key }?.value } else { return nil } }
        set {
            guard case .object(var m) = self else { return }
            if let i = m.lastIndex(where: { $0.key == key }) {
                if let newValue { m[i].value = newValue } else { m.remove(at: i) }
            } else if let newValue { m.append(Member(key: key, rawKey: JSONNode.quoted(key), value: newValue)) }
            self = .object(m)
        }
    }

    /// Two space indentation, the way both agents write their own files.
    func text(_ indent: String = "") -> String {
        let inner = indent + "  "
        switch self {
        case .raw(let r): return r
        case .array(let items):
            return items.isEmpty ? "[]" : "[\n" + items.map { inner + $0.text(inner) }.joined(separator: ",\n") + "\n\(indent)]"
        case .object(let members):
            return members.isEmpty ? "{}" : "{\n" + members.map { "\(inner)\($0.rawKey): \($0.value.text(inner))" }.joined(separator: ",\n") + "\n\(indent)}"
        }
    }

    // MARK: Reading. The input is already known to be valid.

    private typealias Scalars = Substring.UnicodeScalarView.SubSequence

    private static func skip(_ s: inout Scalars) {
        while let c = s.first, c == " " || c == "\n" || c == "\r" || c == "\t" { s.removeFirst() }
    }

    private static func token(_ s: inout Scalars) -> String {
        var out = String.UnicodeScalarView()
        if s.first == "\"" {
            out.append(s.removeFirst())
            while let c = s.popFirst() {
                out.append(c)
                if c == "\\", let next = s.popFirst() { out.append(next) } else if c == "\"" { break }
            }
        } else {
            while let c = s.first, !",:]} \n\r\t".unicodeScalars.contains(c) { out.append(s.removeFirst()) }
        }
        return String(out)
    }

    private static func read(_ s: inout Scalars, depth: Int) -> JSONNode? {
        skip(&s)
        guard depth < 200, let first = s.first else { return nil }
        if first == "{" || first == "[" {
            s.removeFirst()
            let close: Unicode.Scalar = first == "{" ? "}" : "]"
            var members = [Member](), items = [JSONNode]()
            while true {
                skip(&s)
                if s.first == close { s.removeFirst(); break }
                if s.first == "," { s.removeFirst(); skip(&s) }
                if first == "{" {
                    let rawKey = token(&s)
                    guard let key = JSONNode.raw(rawKey).stringValue else { return nil }
                    skip(&s)
                    guard s.popFirst() == ":", let value = read(&s, depth: depth + 1) else { return nil }
                    members.append(Member(key: key, rawKey: rawKey, value: value))
                } else {
                    guard let value = read(&s, depth: depth + 1) else { return nil }
                    items.append(value)
                }
            }
            return first == "{" ? .object(members) : .array(items)
        }
        let value = token(&s)
        return value.isEmpty ? nil : .raw(value)
    }
}
