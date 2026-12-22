// Writes a scan of a made-up room 3.35 x 2.93 x 2.41 m the way the app writes a real one, and sends it to the PC's
// receiver if an address and code are given. For checking both ends without a phone.
//
//   swift run MadeUpScan <folder> <room id> [<host:port> <code>]
import Foundation
import ScanCore

let size = Vec3(3.35, 2.41, 2.93)
let lens = Lens(fx: 280, fy: 280, cx: 192, cy: 144, width: 384, height: 288)

func depth(_ pose: Pose) -> DepthMap {
    let l = lens.scaled(to: 96, 72)
    var metres: [Float] = []
    for y in 0 ..< 72 {
        for x in 0 ..< 96 {
            let ray = pose.world(l.point(x, y, 1)) - pose.at
            var t = Float.infinity
            for k in 0 ..< 3 where ray[k] != 0 { t = min(t, ((ray[k] > 0 ? size[k] : 0) - pose.at[k]) / ray[k]) }
            metres.append(t)
        }
    }
    return DepthMap(width: 96, height: 72, metres: metres, confidence: Array(repeating: 2, count: metres.count))
}

let args = CommandLine.arguments
guard args.count == 3 || args.count == 5 else { fatalError("swift run MadeUpScan <folder> <room id> [<host:port> <code>]") }
let visit = URL(fileURLWithPath: args[1])
let room = try RoomWriter(visit: visit, id: args[2])
for i in 0 ..< 72 {
    let yaw = Float(i) * 15 * .pi / 180, pitch = [Float(0.55), 0, -0.55][i / 24]
    let ahead = Vec3(cosf(yaw) * cosf(pitch), sinf(pitch), sinf(yaw) * cosf(pitch))
    let right = Vec3(-sinf(yaw), 0, cosf(yaw))
    let up = Vec3(right.y * ahead.z - right.z * ahead.y, right.z * ahead.x - right.x * ahead.z, right.x * ahead.y - right.y * ahead.x)
    let pose = Pose(right: right, up: up, back: -ahead, at: Vec3(1.6, 1.45, 1.4))
    try room.add(time: Double(i) / 5, jpeg: nil, lens: lens, depth: depth(pose), pose: pose)
}
try room.finish(marks: [], surfaces: [])
try Visit.close(visit, device: "made up", checksum: SHA256.hex)
print("written")
if args.count == 5 {
    let token = try await Sender.pair(wire: HTTPWire(address: args[3]), code: args[4], device: "made up")
    let sender = Sender(wire: try HTTPWire(address: args[3], token: token))
    print("rooms asked for:", try await sender.tasks().rooms.count)
    try await sender.send(visit)
    print("sent")
}
