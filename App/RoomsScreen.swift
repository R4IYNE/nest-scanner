import ScanCore
import SwiftUI

struct RoomsScreen: View {
    @EnvironmentObject private var home: Home
    @EnvironmentObject private var scanner: Scanner
    @State private var room: Tasks.Room?
    @State private var showSend = false
    @State private var askDelete = false
    /// Back to the planner, when the rooms are shown over it.
    var back: (@MainActor () -> Void)?

    private var rooms: [Tasks.Room] { home.tasks?.rooms ?? [] }

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    if let back { Button(action: back) { Label("Nest Planner", systemImage: "chevron.left") } }
                    Text("Your home").font(.largeTitle.bold())
                    Text("\(rooms.filter { home.shapes[$0.id] != nil }.count) of \(rooms.count) rooms scanned")
                        .font(.system(.body, design: .monospaced))
                        .foregroundStyle(Color(Neon.cyan))
                    if !home.together.isEmpty { Hologram(rooms: home.together).frame(height: 260) }
                    ForEach(rooms) { r in
                        Button { room = r } label: { row(r) }.buttonStyle(.plain)
                    }
                    if home.copies { Button("Delete the phone's copy of what was sent") { askDelete = true } }
                }
                .padding(20)
            }
            if !home.unsent.isEmpty {
                Button("Send \(home.unsent.count) \(home.unsent.count == 1 ? "room" : "rooms") to the PC") {
                    scanner.rest()
                    showSend = true
                }
                .buttonStyle(BigButton())
                .padding(20)
            }
        }
        .background(.black)
        .preferredColorScheme(.dark)
        .fullScreenCover(item: $room) { ScanScreen(room: $0).preferredColorScheme(.dark) }
        .confirmationDialog("The PC has these scans and has checked them. Delete them from the phone?", isPresented: $askDelete, titleVisibility: .visible) {
            Button("Delete them", role: .destructive) { home.deleteSentCopies() }
        }
        .sheet(isPresented: $showSend, onDismiss: home.closeSending) { SendScreen().preferredColorScheme(.dark) }
    }

    private func row(_ r: Tasks.Room) -> some View {
        let shape = home.shapes[r.id]
        return HStack {
            Image(systemName: shape == nil ? "viewfinder" : "checkmark.circle.fill")
                .foregroundStyle(Color(shape == nil ? Neon.cyan : Neon.green))
            Text(r.name)
            Spacer()
            if let shape {
                Text("\(percent(shape.whole))\(shape.sent ? ", sent" : "")")
                    .font(.system(.footnote, design: .monospaced))
                    .foregroundStyle(.secondary)
            }
        }
        .modifier(Panelled(colour: Color(shape == nil ? Neon.cyan : Neon.green)))
        .contentShape(Rectangle())
    }
}

/// Whole percents, rounded down, so that 100% means all of it.
func percent(_ part: Float) -> String { "\(Int(part * 100))%" }

struct SendScreen: View {
    @EnvironmentObject private var home: Home
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text("Send to the PC").font(.title.bold())
            switch home.sending {
            case .done:
                Text("The PC has every file and has checked them.")
                Button("Delete the phone's copy") {
                    home.deleteSentCopies()
                    dismiss()
                }
                .buttonStyle(BigButton())
                Button("Keep it for now") { dismiss() }
            case .checking:
                ProgressView("Getting the files ready")
            case let .sending(part):
                Bar(name: "Sending", part: Float(part))
                Text("Keep this app open and the phone near the router.").foregroundStyle(.secondary)
            case .no, .failed:
                if case let .failed(why) = home.sending {
                    Text(why).foregroundStyle(Color(Neon.amber))
                    Text("Nothing is lost. Sending goes on from where it stopped.").foregroundStyle(.secondary)
                }
                if home.paired {
                    Button("Send") { Task { await home.send() } }.buttonStyle(BigButton())
                    if case .failed = home.sending { Button("Pair with the PC again") { home.unpair() } }
                } else {
                    PairFields { Task { await home.send() } }
                }
            }
            Spacer()
        }
        .padding(24)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.black)
        .interactiveDismissDisabled(busy)
    }

    private var busy: Bool {
        switch home.sending {
        case .checking, .sending: return true
        default: return false
        }
    }
}
