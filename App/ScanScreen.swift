import ARKit
import ScanCore
import SwiftUI

private struct Camera: UIViewRepresentable {
    let view: ARSCNView
    func makeUIView(context: Context) -> ARSCNView { view }
    func updateUIView(_: ARSCNView, context: Context) {}
}

/// A bar that shows a share of something really counted.
struct Bar: View {
    var name: String
    var part: Float
    var count: String?

    var body: some View {
        let full = part >= 0.999
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(name)
                Spacer()
                Text(count ?? percent(part))
            }
            .font(.system(.caption, design: .monospaced))
            GeometryReader { g in
                ZStack(alignment: .leading) {
                    Capsule().fill(.white.opacity(0.14))
                    Capsule()
                        .fill(Color(full ? Neon.green : Neon.cyan))
                        .frame(width: g.size.width * CGFloat(min(1, max(0, part))))
                        .shadow(color: Color(full ? Neon.green : Neon.cyan), radius: 5)
                }
            }
            .frame(height: 5)
            .animation(.easeOut(duration: 0.4), value: part)
        }
    }
}

struct ScanScreen: View {
    @EnvironmentObject private var home: Home
    @EnvironmentObject private var scanner: Scanner
    @Environment(\.dismiss) private var dismiss
    let room: Tasks.Room

    @State private var piece: Tasks.Piece?
    @State private var askGaps = false
    @State private var askLeave = false

    var body: some View {
        ZStack {
            Camera(view: scanner.view).ignoresSafeArea()
            Color.black.opacity(0.25).ignoresSafeArea().allowsHitTesting(false)
            switch scanner.stage {
            case .idle: ProgressView()
            case .findingPlace: findingPlace
            case .scanning: scanning
            case .saving: ProgressView("Building the room").modifier(Panelled())
            case let .done(shape): done(shape)
            case let .failed(why): failed(why)
            }
        }
        .task {
            do {
                await scanner.start(room: room.id, visit: try home.visitFolder())
            } catch {
                home.objectWillChange.send()
                dismiss()
            }
        }
        .onChange(of: scanner.stage) { _, now in
            if case let .done(shape) = now {
                home.add(shape, for: room.id, pieces: scanner.marks.filter { $0.type == "piece" }.map(\.id))
            }
        }
    }

    private func close() {
        scanner.leave()
        dismiss()
    }

    // MARK: scanning

    private var scanning: some View {
        VStack(spacing: 10) {
            top
            Text(scanner.advice.text)
                .font(.callout.bold())
                .foregroundStyle(scanner.advice.warning ? .black : .white)
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .background(scanner.advice.warning ? Color(Neon.amber) : .black.opacity(0.5), in: Capsule())
            Spacer()
            if looking { reticle }
            Spacer()
            if let piece { pieceCard(piece) } else if let blank { blankCard(blank) }
            bottom
        }
        .padding(16)
        .confirmationDialog("Finish with gaps?", isPresented: $askGaps, titleVisibility: .visible) {
            Button("Finish anyway") { scanner.finish() }
            Button("Keep scanning", role: .cancel) {}
        } message: {
            Text(gaps)
        }
        .confirmationDialog("Leave this room? What you have scanned of it will not be kept.", isPresented: $askLeave, titleVisibility: .visible) {
            Button("Leave", role: .destructive, action: close)
            Button("Stay", role: .cancel) {}
        }
    }

    private var top: some View {
        let p = scanner.progress
        return VStack(spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                Button { askLeave = true } label: { Image(systemName: "xmark").padding(6) }
                    .accessibilityLabel("Leave this room")
                Text(room.name).font(.headline)
                Spacer()
                Text(percent(p.whole)).font(.system(.title, design: .monospaced).bold()).foregroundStyle(Color(Neon.cyan))
            }
            HStack(spacing: 14) {
                Bar(name: "Walls", part: p.walls)
                Bar(name: "Ceiling", part: p.ceiling)
            }
            HStack(spacing: 14) {
                Bar(name: "Floor", part: p.floor)
                Bar(name: "Corners", part: p.corners.isEmpty ? 0 : Float(p.locked) / Float(p.corners.count),
                    count: "\(p.locked) of \(p.corners.count)")
            }
        }
        .modifier(Panelled())
    }

    private var bottom: some View {
        HStack(spacing: 12) {
            if !pieces.isEmpty {
                Menu {
                    ForEach(pieces) { p in
                        Button(p.ask) {
                            scanner.forgetFirstEnd()
                            piece = p
                        }
                    }
                } label: {
                    Image(systemName: "ruler").frame(width: 50, height: 50).background(.black.opacity(0.6), in: Circle())
                }
                .accessibilityLabel("Check a piece of furniture")
            }
            Button("Finish room") {
                if scanner.progress.whole < 0.9 { askGaps = true } else { scanner.finish() }
            }
            .buttonStyle(BigButton())
            Text("\(scanner.kept)")
                .font(.system(.footnote, design: .monospaced))
                .frame(width: 50)
                .accessibilityLabel("\(scanner.kept) photos kept")
        }
    }

    private var gaps: String {
        let p = scanner.progress
        return "Walls \(percent(p.walls)), ceiling \(percent(p.ceiling)), floor \(percent(p.floor)), "
            + "corners \(p.locked) of \(p.corners.count). Whatever is missing cannot be measured."
    }

    // MARK: finding things

    private var blank: Tasks.Blank? {
        let answered = Set(scanner.marks.filter { $0.type == "blank" }.map(\.id))
        return home.tasks?.blanks.first { $0.room == room.id && !answered.contains($0.id) }
    }

    private var pieces: [Tasks.Piece] {
        let done = Set(home.measured + scanner.marks.filter { $0.type == "piece" }.map(\.id))
        return (home.tasks?.pieces ?? []).filter { !done.contains($0.id) }
    }

    private var looking: Bool { piece != nil || blank != nil }

    private var reticle: some View {
        let sure = scanner.aim != nil
        return Circle()
            .stroke(Color(sure ? Neon.green : Neon.amber), style: StrokeStyle(lineWidth: 2, dash: sure ? [] : [6, 5]))
            .frame(width: 46, height: 46)
            .overlay(Circle().fill(Color(sure ? Neon.green : Neon.amber)).frame(width: 5, height: 5))
    }

    private func blankCard(_ b: Tasks.Blank) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Find: \(b.ask)").font(.headline)
            Text("Put the circle on it, wait for green, then press Mark.").font(.footnote).foregroundStyle(.secondary)
            HStack {
                Button("Mark") { scanner.markFound(b) }.buttonStyle(BigButton()).disabled(scanner.aim == nil)
                Button("Not here") { scanner.markNotHere(b) }.frame(maxWidth: .infinity)
            }
        }
        .modifier(Panelled())
    }

    private func pieceCard(_ p: Tasks.Piece) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(p.ask).font(.headline)
            Text(scanner.firstEnd == nil ? "Put the circle just inside one end, wait for green, then press Mark."
                : "Now the other end.").font(.footnote).foregroundStyle(.secondary)
            HStack {
                Button(scanner.firstEnd == nil ? "Mark first end" : "Mark other end") {
                    if scanner.markEnd(of: p) { piece = nil }
                }
                .buttonStyle(BigButton())
                .disabled(scanner.aim == nil)
                Button("Skip") {
                    scanner.forgetFirstEnd()
                    piece = nil
                }
                .frame(maxWidth: .infinity)
            }
        }
        .modifier(Panelled(colour: Color(Neon.amber)))
    }

    // MARK: the other stages

    private var findingPlace: some View {
        VStack(spacing: 14) {
            Text("Finding where you left off").font(.headline)
            Text("Point the phone at the last room you scanned.")
            Button("Start fresh instead") { scanner.startFresh() }.buttonStyle(BigButton())
            Text("Rooms you already have stay good. They just will not be drawn joined to the new ones.")
                .font(.footnote).foregroundStyle(.secondary)
            Button("Back", action: close)
        }
        .modifier(Panelled())
        .padding(24)
    }

    private func done(_ shape: RoomShape) -> some View {
        VStack(spacing: 14) {
            Text("\(room.name) is in").font(.title.bold())
            if shape.surfaces.isEmpty {
                Text("No walls were recognised, but every photo and depth reading is kept.")
            } else {
                Hologram(rooms: [shape]).frame(height: 320)
                Text("These lines are a rough guide. Your PC measures from the photos and depth.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
            Text("\(percent(shape.whole)) covered, \(scanner.kept) photos")
                .font(.system(.body, design: .monospaced))
                .foregroundStyle(Color(Neon.green))
            if let early = scanner.endedEarly {
                Text("It stopped before you pressed Finish: \(early) Scan the room again if it is far from covered.")
                    .foregroundStyle(Color(Neon.amber))
            }
            Button("Next room", action: close).buttonStyle(BigButton())
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(.black.opacity(0.85))
    }

    private func failed(_ why: String) -> some View {
        VStack(spacing: 14) {
            Text(why)
            Button("Back", action: close).buttonStyle(BigButton())
        }
        .modifier(Panelled(colour: Color(Neon.amber)))
        .padding(24)
    }
}
