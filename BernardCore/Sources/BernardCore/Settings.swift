import Foundation
import Security

private var group: String {
    Bundle.main.object(forInfoDictionaryKey: "BernardGroup") as? String ?? "group.com.diegocp01.Bernard"
}

public struct Settings: Codable, Equatable, Sendable {
    public var server = "http://127.0.0.1:8000"
    public var demo = true
    public var textModel = "gpt-5.4-mini"
    public var visionModel = "gpt-5.4-mini"
    public var realtimeModel = "gpt-realtime-2.1"
    public var voice = "marin"
    public var language = "English"
    public var length = "Balanced"
    public var style = ""
    public var instructions = ""
    public var textOnly = false
    public var historyEnabled = false
    public init() {}

    private static var defaults: UserDefaults { UserDefaults(suiteName: group) ?? .standard }
    public static func load() -> Self {
        guard let data = defaults.data(forKey: "preferences-v1"),
              let settings = try? JSONDecoder().decode(Self.self, from: data) else { return Self() }
        return settings
    }
    public func save() throws {
        Self.defaults.set(try JSONEncoder().encode(self), forKey: "preferences-v1")
    }

    public func endpoint() throws -> URL {
        guard let url = URL(string: server), let host = url.host, !host.isEmpty,
              url.user == nil, url.password == nil, url.fragment == nil, url.query == nil,
              url.path.isEmpty || url.path == "/" else { throw ClientError.invalidServer }
        if url.scheme == "https" { return url }
        #if targetEnvironment(simulator)
        if url.scheme == "http", ["127.0.0.1", "localhost"].contains(host) { return url }
        #endif
        throw ClientError.invalidServer
    }
}

private enum Vault {
    static func query(_ key: String) -> [String: Any] {
        [kSecClass as String: kSecClassGenericPassword, kSecAttrAccessGroup as String: group,
         kSecAttrService as String: "Bernard", kSecAttrAccount as String: key]
    }
    static func get(_ key: String) -> Data? {
        var q = query(key)
        q[kSecReturnData as String] = true
        var value: CFTypeRef?
        guard SecItemCopyMatching(q as CFDictionary, &value) == errSecSuccess else { return nil }
        return value as? Data
    }
    static func put(_ key: String, _ data: Data) throws {
        let q = query(key)
        let attrs: [String: Any] = [kSecValueData as String: data,
            kSecAttrAccessible as String: kSecAttrAccessibleWhenUnlockedThisDeviceOnly]
        var result = SecItemUpdate(q as CFDictionary, attrs as CFDictionary)
        if result == errSecItemNotFound {
            result = SecItemAdd(q.merging(attrs) { _, new in new } as CFDictionary, nil)
        }
        guard result == errSecSuccess else { throw ClientError.keychain }
    }
    static func remove(_ key: String) { SecItemDelete(query(key) as CFDictionary) }
}

public enum Pairing {
    private struct Token: Codable { var server: String; var value: String }
    public static func token(for server: String) -> String? {
        guard let data = Vault.get("pairing"), let t = try? JSONDecoder().decode(Token.self, from: data),
              t.server == server else { return nil }
        return t.value
    }
    public static func save(_ value: String, for server: String) throws {
        guard !value.isEmpty, !value.hasPrefix("sk-"), !value.contains(where: { $0.isWhitespace }) else {
            throw ClientError.unpaired
        }
        if value.contains("|"), LocalPairing(value)?.server != server { throw ClientError.unpaired }
        try Vault.put("pairing", JSONEncoder().encode(Token(server: server, value: value)))
    }
    public static func forget() { Vault.remove("pairing") }
}
