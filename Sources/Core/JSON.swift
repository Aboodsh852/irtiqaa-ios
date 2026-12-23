import Foundation

/// The API uses SQLite booleans (0/1), booleans, and nullable numeric fields.
/// Preserve that wire representation instead of silently dropping entire responses.
enum JSON: Codable, Equatable, Identifiable {
    case object([String: JSON]), array([JSON]), string(String), number(Double), bool(Bool), null
    init(from decoder: Decoder) throws {
        let c = try decoder.singleValueContainer()
        if c.decodeNil() { self = .null }
        else if let v = try? c.decode(Bool.self) { self = .bool(v) }
        else if let v = try? c.decode(Double.self) { self = .number(v) }
        else if let v = try? c.decode(String.self) { self = .string(v) }
        else if let v = try? c.decode([String: JSON].self) { self = .object(v) }
        else { self = .array(try c.decode([JSON].self)) }
    }
    func encode(to encoder: Encoder) throws {
        var c = encoder.singleValueContainer()
        switch self {
        case .object(let v): try c.encode(v)
        case .array(let v): try c.encode(v)
        case .string(let v): try c.encode(v)
        case .number(let v): try c.encode(v)
        case .bool(let v): try c.encode(v)
        case .null: try c.encodeNil()
        }
    }
    subscript(_ key: String) -> JSON { if case .object(let v) = self { return v[key] ?? .null }; return .null }
    var rows: [JSON] { if case .array(let v) = self { return v }; return [] }
    var text: String {
        switch self {
        case .string(let v): return v
        case .number(let v): return v.rounded() == v ? String(format: "%.0f", v) : String(v)
        default: return ""
        }
    }
    var double: Double { if case .number(let v) = self { return v }; return Double(text) ?? 0 }
    var int: Int { Int(double) }
    var flag: Bool { if case .bool(let v) = self { return v }; return double != 0 || text == "true" }
    var exists: Bool { self != .null }
    var id: String { self["id"].text }
    func setting(_ key: String, _ value: JSON) -> JSON {
        var result: [String: JSON] = [:]
        if case .object(let current) = self { result = current }
        result[key] = value
        return .object(result)
    }
    static func decode(_ data: Data) throws -> JSON { try JSONDecoder().decode(JSON.self, from: data) }
}

func apiQuery(_ path: String, _ parameters: [String: String]) -> String {
    var parts = URLComponents()
    parts.path = path
    parts.queryItems = parameters.sorted { $0.key < $1.key }.map { URLQueryItem(name: $0.key, value: $0.value) }
    return parts.string ?? path
}

func safeURL(_ text: String) -> URL? {
    guard let url = URL(string: text), ["https", "http"].contains(url.scheme?.lowercased() ?? ""), url.host != nil else { return nil }
    return url
}

func arabicDate(_ value: JSON) -> String {
    guard value.double > 0 else { return "" }
    let formatter = DateFormatter()
    formatter.locale = Locale(identifier: "ar-u-nu-latn")
    formatter.dateStyle = .medium
    return formatter.string(from: Date(timeIntervalSince1970: value.double))
}
