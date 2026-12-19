import Foundation

typealias Fields = [String: Any]

extension Dictionary where Key == String, Value == Any {
    func string(_ key: String) -> String { self[key] as? String ?? "" }
    func object(_ key: String) -> Fields { self[key] as? Fields ?? [:] }
    func rows(_ key: String) -> [Fields] { self[key] as? [Fields] ?? [] }
    func number(_ key: String) -> Int { self[key] as? Int ?? Int(string(key)) ?? 0 }
    func flag(_ key: String) -> Bool { self[key] as? Bool ?? false }
    func bytes(_ key: String) -> Data? { Data(base64Encoded: string(key)) }
}
