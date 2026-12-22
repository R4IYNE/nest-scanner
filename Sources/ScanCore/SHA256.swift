import Foundation

/// SHA-256 in plain Swift, for computers without CryptoKit. The app uses CryptoKit, which is far quicker.
public enum SHA256 {
    private static let k: [UInt32] = {
        // the fractional parts of the cube roots of the first 64 primes
        var primes: [Int] = [], n = 2
        while primes.count < 64 {
            if !primes.contains(where: { n % $0 == 0 }) { primes.append(n) }
            n += 1
        }
        return primes.map { root($0, 3) }
    }()

    private static func root(_ n: Int, _ power: Int) -> UInt32 {
        // floor(root * 2^32) by bisection in whole numbers, so no rounding of floating point can creep in
        var lo: UInt64 = 0, hi: UInt64 = 1 << 37
        func over(_ x: UInt64) -> Bool {  // x^power > n * 2^(32 * power)
            var words: [UInt64] = [1]
            for _ in 0 ..< power {
                var carry: UInt64 = 0
                var next: [UInt64] = Array(repeating: 0, count: words.count + 2)
                for (i, w) in words.enumerated() {
                    let low = w * (x & 0xFFFF_FFFF) + next[i] + carry
                    next[i] = low & 0xFFFF_FFFF
                    carry = low >> 32
                    next[i + 1] += w * (x >> 32)
                }
                next[words.count] += carry
                for i in 0 ..< next.count - 1 {
                    next[i + 1] += next[i] >> 32
                    next[i] &= 0xFFFF_FFFF
                }
                words = next
            }
            var want = Array(repeating: UInt64(0), count: words.count)
            want[power] = UInt64(n)
            for i in stride(from: words.count - 1, through: 0, by: -1) where words[i] != want[i] { return words[i] > want[i] }
            return false
        }
        while hi - lo > 1 {
            let mid = (lo + hi) / 2
            if over(mid) { hi = mid } else { lo = mid }
        }
        return UInt32(truncatingIfNeeded: lo)
    }

    private static let start: [UInt32] = [2, 3, 5, 7, 11, 13, 17, 19].map { root($0, 2) }

    public static func hex(_ url: URL) throws -> String { hex(try Data(contentsOf: url)) }

    public static func hex(_ data: Data) -> String {
        var bytes = [UInt8](data)
        let bits = UInt64(bytes.count) * 8
        bytes.append(0x80)
        while bytes.count % 64 != 56 { bytes.append(0) }
        for s in stride(from: 56, through: 0, by: -8) { bytes.append(UInt8(truncatingIfNeeded: bits >> UInt64(s))) }
        func spin(_ x: UInt32, _ n: UInt32) -> UInt32 { (x >> n) | (x << (32 - n)) }
        var h = start
        var w = [UInt32](repeating: 0, count: 64)
        for block in stride(from: 0, to: bytes.count, by: 64) {
            for i in 0 ..< 16 {
                let j = block + i * 4
                w[i] = UInt32(bytes[j]) << 24 | UInt32(bytes[j + 1]) << 16 | UInt32(bytes[j + 2]) << 8 | UInt32(bytes[j + 3])
            }
            for i in 16 ..< 64 {
                let a = spin(w[i - 15], 7) ^ spin(w[i - 15], 18) ^ (w[i - 15] >> 3)
                let b = spin(w[i - 2], 17) ^ spin(w[i - 2], 19) ^ (w[i - 2] >> 10)
                w[i] = w[i - 16] &+ a &+ w[i - 7] &+ b
            }
            var v = h
            for i in 0 ..< 64 {
                let s1 = spin(v[4], 6) ^ spin(v[4], 11) ^ spin(v[4], 25)
                let pick = (v[4] & v[5]) ^ (~v[4] & v[6])
                let t1 = v[7] &+ s1 &+ pick &+ k[i] &+ w[i]
                let s0 = spin(v[0], 2) ^ spin(v[0], 13) ^ spin(v[0], 22)
                let most = (v[0] & v[1]) ^ (v[0] & v[2]) ^ (v[1] & v[2])
                v = [t1 &+ s0 &+ most, v[0], v[1], v[2], v[3] &+ t1, v[4], v[5], v[6]]
            }
            for i in 0 ..< 8 { h[i] = h[i] &+ v[i] }
        }
        return h.map { String(format: "%08x", $0) }.joined()
    }
}
