// Stand-in, see Apple.swift.
import Foundation

public struct SHA256 {
    public typealias Digest = [UInt8]
    public init() {}
    public mutating func update<D: DataProtocol>(data: D) {}
    public func finalize() -> Digest { [] }
}
