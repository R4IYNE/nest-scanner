import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// What the PC asks for when the phone pairs. Nothing about the home is in the app itself.
public struct Tasks: Codable, Equatable, Sendable {
    public struct Room: Codable, Equatable, Identifiable, Sendable { public var id, name: String }
    public struct Blank: Codable, Equatable, Identifiable, Sendable { public var id, room, ask: String }
    public struct Piece: Codable, Equatable, Identifiable, Sendable {
        public var id: String
        public var axis: Int
        public var ask: String
    }

    public var rooms: [Room]
    public var blanks: [Blank]
    public var pieces: [Piece]
    /// The planner's web address.
    public var planner: String?

    /// The list comes over plain HTTP, but the planner has a sign-in: only a secure address will do for it.
    public var site: URL? {
        guard let planner, let url = URL(string: planner), url.scheme == "https", url.host != nil else { return nil }
        return url
    }
}

/// The planner's own pages stay in the app. A link to any other site, a shop's for instance, goes to the browser.
public func leaves(_ site: URL, to link: URL) -> Bool {
    (link.scheme == "https" || link.scheme == "http") && link.host != site.host
}

public enum SendError: Error, Equatable, LocalizedError {
    case refused(Int, String)
    case notAnAddress
    case keepsFailing([String])

    public var errorDescription: String? {
        switch self {
        case let .refused(_, why): return "The PC said: \(why)."
        case .notAnAddress: return "That does not look like the address the PC shows, for example 192.168.1.20:8737."
        case let .keepsFailing(files): return "\(files.count) files keep arriving damaged. Move closer to the router and send again."
        }
    }
}

/// One request and its answer; the tests put a pretend PC here.
public protocol Wire: Sendable {
    func ask(_ method: String, _ path: String, body: Data?) async throws -> (status: Int, data: Data)
}

public struct HTTPWire: Wire {
    let base: URL
    let token: String?
    let session: URLSession

    /// `address` as the PC prints it: host:port.
    public init(address: String, token: String? = nil) throws {
        let typed = address.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let parts = URLComponents(string: "http://\(typed)"), let host = parts.host, !host.isEmpty, parts.port != nil,
              parts.path.isEmpty, parts.query == nil, parts.user == nil, let url = parts.url else { throw SendError.notAnAddress }
        base = url
        self.token = token
        let c = URLSessionConfiguration.ephemeral
        c.timeoutIntervalForRequest = 600  // checking gigabytes at the end takes the PC a while
        session = URLSession(configuration: c)
    }

    public func ask(_ method: String, _ path: String, body: Data?) async throws -> (status: Int, data: Data) {
        guard let url = URL(string: base.absoluteString + path) else { throw SendError.notAnAddress }
        var r = URLRequest(url: url)
        r.httpMethod = method
        if let token { r.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization") }
        r.setValue(method == "PUT" ? "application/octet-stream" : "application/json", forHTTPHeaderField: "Content-Type")
        let request = r
        return try await withCheckedThrowingContinuation { done in
            let answer: @Sendable (Data?, URLResponse?, Error?) -> Void = { data, response, error in
                if let error { return done.resume(throwing: error) }
                done.resume(returning: ((response as? HTTPURLResponse)?.statusCode ?? 0, data ?? Data()))
            }
            // a GET sent as an upload is refused before it leaves
            (method == "GET" ? session.dataTask(with: request, completionHandler: answer)
                : session.uploadTask(with: request, from: body ?? Data(), completionHandler: answer)).resume()
        }
    }
}

/// Sends a closed visit, going on from whatever the PC already has.
public struct Sender: Sendable {
    private struct Started: Decodable { var done: Bool, have: [String: Int] }
    private struct Have: Decodable { var have: Int }
    private struct Finished: Decodable { var ok: Bool, bad: [String] }
    private struct Refusal: Decodable { var error: String }

    let wire: Wire
    var piece = 4 << 20  // bytes a request

    public init(wire: Wire) { self.wire = wire }

    init(wire: Wire, piece: Int) { (self.wire, self.piece) = (wire, piece) }

    public static func pair(wire: Wire, code: String, device: String) async throws -> String {
        struct Token: Decodable { var token: String }
        let body = try JSONEncoder().encode(["code": code, "device": device])
        return try await Sender(wire: wire).read(Token.self, "POST", "/pair", body).token
    }

    public func tasks() async throws -> Tasks { try await read(Tasks.self, "GET", "/tasks", nil) }

    private func read<T: Decodable>(_: T.Type, _ method: String, _ path: String, _ body: Data?) async throws -> T {
        let (status, data) = try await wire.ask(method, path, body: body)
        guard status == 200 else { throw refusal(status, data) }
        return try JSONDecoder().decode(T.self, from: data)
    }

    private func refusal(_ status: Int, _ data: Data) -> SendError {
        .refused(status, (try? JSONDecoder().decode(Refusal.self, from: data).error) ?? "error \(status)")
    }

    /// `progress` runs from 0 to 1 by bytes the PC has taken.
    public func send(_ visit: URL, progress: @Sendable (Double) -> Void = { _ in }) async throws {
        let raw = try Data(contentsOf: visit.appendingPathComponent("manifest.json"))
        let m = try JSONDecoder().decode(Manifest.self, from: raw)
        let total = max(1, m.files.reduce(0) { $0 + $1.bytes })
        var bad: [String] = []
        for _ in 0 ..< 3 {
            let start = try await read(Started.self, "POST", "/visits/\(m.visit)", raw)
            if start.done { return progress(1) }
            var sent = start.have.values.reduce(0, +)
            progress(Double(sent) / Double(total))
            for f in m.files {
                let from = start.have[f.path] ?? 0
                // an empty file still has to be made
                if from >= f.bytes, f.bytes > 0 || start.have[f.path] != nil { continue }
                try await send(f, of: visit, name: m.visit, from: from) { n in
                    sent += n
                    progress(min(1, Double(sent) / Double(total)))
                }
            }
            let end = try await read(Finished.self, "POST", "/visits/\(m.visit)/finish", nil)
            if end.ok { return progress(1) }
            bad = end.bad
        }
        throw SendError.keepsFailing(bad)
    }

    private func send(_ f: Manifest.File, of visit: URL, name: String, from: Int, sent: (Int) -> Void) async throws {
        let h = try FileHandle(forReadingFrom: visit.appendingPathComponent(f.path))
        defer { try? h.close() }
        var at = from, slips = 0
        repeat {
            try Task.checkCancellation()
            try h.seek(toOffset: UInt64(at))
            let part = try h.read(upToCount: min(piece, f.bytes - at)) ?? Data()
            let (status, data) = try await wire.ask("PUT", "/visits/\(name)/files/\(f.path)?at=\(at)", body: part)
            if status == 409, slips < 5, let have = try? JSONDecoder().decode(Have.self, from: data).have {
                slips += 1  // an answer went missing on the way: go on from what the PC does have
                sent(have - at)
                at = have
                continue
            }
            guard status == 200 else { throw refusal(status, data) }
            sent(part.count)
            at += part.count
            if part.isEmpty { break }
        } while at < f.bytes
    }
}
