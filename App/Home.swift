import ScanCore
import SwiftUI

/// What the phone knows about the visit: the PC's list, the rooms done, and the sending.
@MainActor
final class Home: ObservableObject {
    enum Sending: Equatable { case no, checking, sending(Double), failed(String), done }

    @Published private(set) var tasks: Tasks?
    @Published private(set) var shapes: [String: RoomShape] = [:]
    @Published private(set) var measured: [String]
    @Published private(set) var paired = false
    @Published private(set) var sending = Sending.no
    @Published var address: String

    /// Whether scans the PC already has are still on the phone too.
    @Published private(set) var copies = false

    private var token: String?
    private let kept = UserDefaults.standard
    private static let folder = URL.documentsDirectory
    private static let tasksFile = folder.appendingPathComponent("tasks.json")
    private static let shapesFile = folder.appendingPathComponent("rooms.json")

    init() {
        address = kept.string(forKey: "address") ?? ""
        measured = kept.stringArray(forKey: "measured") ?? []
        tasks = Self.read(Self.tasksFile)
        shapes = Self.read(Self.shapesFile) ?? [:]
        token = kept.string(forKey: "token")
        paired = token != nil
        copies = !sentCopies.isEmpty
    }

    private static func read<T: Decodable>(_ url: URL) -> T? {
        (try? Data(contentsOf: url)).flatMap { try? JSONDecoder().decode(T.self, from: $0) }
    }

    // MARK: the visit

    /// The folder scans go into, made when first asked for. A sent visit is closed: rooms after it start a new one.
    func visitFolder() throws -> URL {
        let name = kept.string(forKey: "visit") ?? Visit.name()
        kept.set(name, forKey: "visit")
        let url = Self.folder.appendingPathComponent("Scans").appendingPathComponent(name)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    func add(_ shape: RoomShape, for room: String, pieces: [String]) {
        shapes[room] = shape
        measured += pieces
        kept.set(measured, forKey: "measured")
        saveShapes()
    }

    private func saveShapes() {
        try? JSONEncoder().encode(shapes).write(to: Self.shapesFile, options: .atomic)
    }

    var unsent: [String] { shapes.filter { !$0.value.sent }.keys.sorted() }

    /// The rooms that share a coordinate frame with the one scanned most of, for drawing them joined up.
    var together: [RoomShape] {
        let groups = Dictionary(grouping: shapes.values, by: \.home)
        return groups.values.max { $0.count < $1.count } ?? []
    }

    // MARK: the PC

    static let device: String = {
        var u = utsname()
        uname(&u)
        return withUnsafeBytes(of: &u.machine) { String(decoding: $0.prefix { $0 != 0 }, as: UTF8.self) }
    }()

    func pair(code: String) async throws {
        let token = try await Sender.pair(wire: HTTPWire(address: address), code: code.trimmingCharacters(in: .whitespaces), device: Self.device)
        let list = try await Sender(wire: HTTPWire(address: address, token: token)).tasks()
        self.token = token
        paired = true
        kept.set(token, forKey: "token")
        kept.set(address, forKey: "address")
        try take(list)
    }

    /// For when the PC has moved to another address, or no longer knows this phone.
    func unpair() {
        (token, paired) = (nil, false)
        kept.removeObject(forKey: "token")
    }

    private func take(_ list: Tasks) throws {
        tasks = list
        try JSONEncoder().encode(list).write(to: Self.tasksFile, options: .atomic)
    }

    func send() async {
        guard let token, sending != .checking else { return }
        if case .sending = sending { return }
        sending = .checking
        UIApplication.shared.isIdleTimerDisabled = true
        defer { UIApplication.shared.isIdleTimerDisabled = false }
        do {
            let sender = try Sender(wire: HTTPWire(address: address, token: token))
            try take(await sender.tasks())  // first, as it finds out at once whether the PC is there and knows this phone
            let folder = try visitFolder(), device = Self.device
            let rooms = try await Task.detached { try Visit.close(folder, device: device, checksum: checksum).rooms.map(\.id) }.value
            sending = .sending(0)
            try await sender.send(folder) { part in
                Task { @MainActor in
                    if case .sending = self.sending { self.sending = .sending(part) }
                }
            }
            for r in rooms { shapes[r]?.sent = true }
            saveShapes()
            kept.removeObject(forKey: "visit")
            copies = true
            sending = .done
        } catch {
            if case let SendError.refused(status, _) = error, status == 401 { unpair() }
            sending = .failed(error.localizedDescription)
        }
    }

    /// Every visit but the open one: a visit is closed only once the PC has checked all of it.
    private var sentCopies: [URL] {
        let scans = Self.folder.appendingPathComponent("Scans"), open = kept.string(forKey: "visit")
        let all = (try? FileManager.default.contentsOfDirectory(at: scans, includingPropertiesForKeys: nil)) ?? []
        return all.filter { $0.lastPathComponent != open }
    }

    func deleteSentCopies() {
        for copy in sentCopies { try? FileManager.default.removeItem(at: copy) }
        copies = !sentCopies.isEmpty
        if sending == .done { sending = .no }
    }

    func closeSending() { if sending == .done { sending = .no } }
}
