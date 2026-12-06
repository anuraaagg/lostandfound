import Foundation
import CoreLocation
import CryptoKit

// MARK: - Rules (one place)

enum Rules {
    static let liveSeconds: TimeInterval = 45        // fresher than this = LIVE
    static let darkSeconds: TimeInterval = 300       // older than this = gone dark → rally point
    static let closeMetres: Double = 22              // below this GPS can't help; flash instead
    static let farMetres: Double = 150
    static let maxHops = 3                           // mesh relay depth
    static let forgetSeconds: TimeInterval = 15 * 60 // relayed spots older than this are dropped
    static let crowdPace = 0.8                       // m/s through a crowd, for "min walk"
    static let broadcastEvery: TimeInterval = 4
}

// MARK: - Data

struct Fix: Codable, Equatable {
    var lat: Double
    var lon: Double
    var acc: Double
    var heading: Double?
    var ts: Date
    var coord: CLLocationCoordinate2D { .init(latitude: lat, longitude: lon) }
}

/// One person's record. Each phone owns its own record (`stamp` = when the owner wrote it);
/// the mesh passes records along and the newest stamp wins.
struct Member: Codable, Identifiable, Equatable {
    var id: String
    var name: String
    var color: Int
    var fix: Fix?
    var battery: Int?
    var sharing: Bool = true
    var stamp: Date = .now
    /// 0 = me, 1 = heard from them directly, 2+ = relayed
    var hops: Int = 0
    /// member id we heard this from (when relayed)
    var via: String?
    /// when we last received this record at all (local clock)
    var heardAt: Date = .now
}

struct Rally: Codable, Equatable {
    var name: String
    var lat: Double
    var lon: Double
    var coord: CLLocationCoordinate2D { .init(latitude: lat, longitude: lon) }
}

struct GroupInfo: Codable, Equatable {
    var code: String          // 6 chars, no ambiguous letters
    var name: String
    var rally: Rally?
    var meetAt: String?
    var creatorId: String
    var stamp: Date = .now
    var endsAt: Date = Calendar.current.date(byAdding: .hour, value: 6, to: .now) ?? .now

    static let alphabet = Array("ABCDEFGHJKMNPQRSTUVWXYZ23456789")
    /// No vowels in new codes, so they never spell a word. Old codes still parse.
    static let makeAlphabet = Array("BCDFGHJKMNPQRSTVWXYZ23456789")
    static func newCode() -> String { String((0..<6).map { _ in makeAlphabet.randomElement()! }) }
    static func pretty(_ code: String) -> String { code.count == 6 ? "\(code.prefix(3))-\(code.suffix(3))" : code }

    /// The QR is the whole group, so joining needs no internet.
    var joinURL: URL {
        var c = URLComponents()
        c.scheme = "lost"; c.host = "join"
        var q = [URLQueryItem(name: "c", value: code), URLQueryItem(name: "n", value: name), URLQueryItem(name: "by", value: creatorId)]
        if let r = rally { q.append(URLQueryItem(name: "r", value: "\(r.lat),\(r.lon),\(r.name)")) }
        if let t = meetAt { q.append(URLQueryItem(name: "t", value: t)) }
        c.queryItems = q
        return c.url!
    }

    static func parse(_ string: String) -> GroupInfo? {
        let raw = string.trimmingCharacters(in: .whitespacesAndNewlines)
        if let u = URLComponents(string: raw), u.scheme == "lost" {
            let q = Dictionary(uniqueKeysWithValues: (u.queryItems ?? []).map { ($0.name, $0.value ?? "") })
            guard let code = q["c"], code.count == 6 else { return nil }
            var g = GroupInfo(code: code, name: q["n"] ?? "Your group", creatorId: q["by"] ?? "")
            if let r = q["r"] {
                let parts = r.split(separator: ",", maxSplits: 2).map(String.init)
                if parts.count == 3, let la = Double(parts[0]), let lo = Double(parts[1]) { g.rally = Rally(name: parts[2], lat: la, lon: lo) }
            }
            g.meetAt = q["t"]
            g.stamp = .distantPast       // anything heard on the mesh is newer
            return g
        }
        let code = raw.uppercased().filter { alphabet.contains($0) }
        guard code.count == 6 else { return nil }
        var g = GroupInfo(code: code, name: "Your group", creatorId: "")
        g.stamp = .distantPast
        return g
    }

    /// Group key: derived from the code. Good enough for a night out; the code is the secret.
    var key: SymmetricKey { SymmetricKey(data: SHA256.hash(data: Data("lost-v1:\(code)".utf8))) }
    /// Public tag peers advertise so phones from other groups ignore each other.
    var tag: String { SHA256.hash(data: Data("lost-tag:\(code)".utf8)).prefix(4).map { String(format: "%02x", $0) }.joined() }
}

// MARK: - Freshness + source

enum Freshness { case live, stale, dark, off }

extension Member {
    func freshness(_ now: Date = .now) -> Freshness {
        guard let f = fix, sharing || hops == 0 else { return .off }
        let a = now.timeIntervalSince(f.ts)
        if a > Rules.darkSeconds { return .dark }
        if a > Rules.liveSeconds { return .stale }
        return .live
    }
    func age(_ now: Date = .now) -> TimeInterval { fix.map { now.timeIntervalSince($0.ts) } ?? .infinity }
    var initial: String { String(name.prefix(1)).uppercased() }
}

// MARK: - Geo

enum Geo {
    static func distance(_ a: CLLocationCoordinate2D, _ b: CLLocationCoordinate2D) -> Double {
        CLLocation(latitude: a.latitude, longitude: a.longitude).distance(from: CLLocation(latitude: b.latitude, longitude: b.longitude))
    }
    static func bearing(_ a: CLLocationCoordinate2D, _ b: CLLocationCoordinate2D) -> Double {
        let φ1 = a.latitude * .pi / 180, φ2 = b.latitude * .pi / 180, Δλ = (b.longitude - a.longitude) * .pi / 180
        let y = sin(Δλ) * cos(φ2), x = cos(φ1) * sin(φ2) - sin(φ1) * cos(φ2) * cos(Δλ)
        return (atan2(y, x) * 180 / .pi + 360).truncatingRemainder(dividingBy: 360)
    }
    /// metres east / north of `origin`
    static func enu(_ origin: CLLocationCoordinate2D, _ p: CLLocationCoordinate2D) -> CGPoint {
        CGPoint(x: (p.longitude - origin.longitude) * 111_320 * cos(origin.latitude * .pi / 180),
                y: (p.latitude - origin.latitude) * 110_540)
    }
    static func offset(_ origin: CLLocationCoordinate2D, east: Double, north: Double) -> CLLocationCoordinate2D {
        CLLocationCoordinate2D(latitude: origin.latitude + north / 110_540,
                               longitude: origin.longitude + east / (111_320 * cos(origin.latitude * .pi / 180)))
    }
    /// -180…180, + = to your right
    static func relative(_ bearing: Double, heading: Double) -> Double {
        (bearing - heading + 540).truncatingRemainder(dividingBy: 360) - 180
    }
}

// MARK: - Words (never false precision)

enum Words {
    static func isClose(_ d: Double, accSum: Double) -> Bool { d < Rules.closeMetres || d < accSum * 0.8 }
    static func distanceParts(_ d: Double) -> (String, String) {
        if d < 100 { return ("\(Int((d / 10).rounded()) * 10)", "m") }
        if d < 1000 { return ("\(Int((d / 50).rounded()) * 50)", "m") }
        return (String(format: "%.1f", d / 1000), "km")
    }
    static func distance(_ d: Double, accSum: Double) -> String {
        if isClose(d, accSum: accSum) { return "close" }
        let (n, u) = distanceParts(d); return "~\(n) \(u)"
    }
    static func age(_ s: TimeInterval) -> String {
        guard s.isFinite else { return "never" }
        let s = max(0, Int(s.rounded()))
        if s < 10 { return "just now" }
        if s < 60 { return "\(s)s ago" }
        return "\(Int((Double(s) / 60).rounded())) min ago"
    }
    static func direction(_ rel: Double) -> String {
        let a = abs(rel), side = rel > 0 ? "right" : "left"
        if a < 18 { return "straight ahead" }
        if a < 65 { return "ahead, bit \(side)" }
        if a < 120 { return "to your \(side)" }
        return "behind you"
    }
    static func walk(_ d: Double) -> String { "\(max(1, Int((d / Rules.crowdPace / 60).rounded()))) min" }
}
