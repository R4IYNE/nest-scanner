import ScanCore
import SwiftUI

@main
struct NestScannerApp: App {
    @UIApplicationDelegateAdaptor private var turning: Turning
    @StateObject private var home = Home()
    @StateObject private var scanner = Scanner()

    var body: some Scene {
        WindowGroup {
            Group {
                if let site = home.tasks?.site {
                    PlannerScreen(address: site)
                } else if home.tasks == nil {
                    PairScreen()
                } else {
                    RoomsScreen()
                }
            }
            .environmentObject(home)
            .environmentObject(scanner)
            .tint(Color(Neon.cyan))
        }
    }
}

struct Panelled: ViewModifier {
    var colour = Color(Neon.cyan)

    func body(content: Content) -> some View {
        content
            .padding(14)
            .background(.black.opacity(0.62), in: RoundedRectangle(cornerRadius: 14))
            .overlay(RoundedRectangle(cornerRadius: 14).stroke(colour.opacity(0.55), lineWidth: 1))
    }
}

struct BigButton: ButtonStyle {
    var colour = Color(Neon.cyan)
    @Environment(\.isEnabled) private var enabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .frame(maxWidth: .infinity, minHeight: 50)
            .foregroundStyle(.black)
            .background(colour.opacity(!enabled ? 0.3 : configuration.isPressed ? 0.7 : 1), in: RoundedRectangle(cornerRadius: 14))
    }
}

/// The address and code the PC prints.
struct PairFields: View {
    @EnvironmentObject private var home: Home
    @State private var code = ""
    @State private var busy = false
    @State private var problem: String?
    var done: () -> Void = {}

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("The PC shows an address and a six-digit code. Both have to be on the same Wi-Fi.")
                .foregroundStyle(.secondary)
            TextField("Address, like 192.168.1.20:8737", text: $home.address)
                .keyboardType(.numbersAndPunctuation)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .modifier(Panelled())
            TextField("Code", text: $code)
                .keyboardType(.numberPad)
                .modifier(Panelled())
            if let problem { Text(problem).foregroundStyle(Color(Neon.amber)) }
            Button(busy ? "Pairing" : "Pair with the PC") {
                busy = true
                problem = nil
                Task {
                    do {
                        try await home.pair(code: code)
                        done()
                    } catch {
                        problem = error.localizedDescription
                    }
                    busy = false
                }
            }
            .buttonStyle(BigButton())
            .disabled(busy || code.isEmpty || home.address.isEmpty)
        }
    }
}

struct PairScreen: View {
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                Text("Nest Planner").font(.largeTitle.bold())
                Text("Pair once with your PC to open your planner and fetch the list of rooms. After that, scanning needs no Wi-Fi.")
                PairFields()
            }
            .padding(24)
        }
        .background(.black)
        .preferredColorScheme(.dark)
    }
}
