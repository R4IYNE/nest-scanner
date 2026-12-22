// Stand-ins, see Apple.swift.
public protocol ObservableObject: AnyObject {}
public struct Changes { public func send() {} }
extension ObservableObject { public var objectWillChange: Changes { Changes() } }
@propertyWrapper public struct Published<T> {
    public var wrappedValue: T
    public init(wrappedValue: T) { self.wrappedValue = wrappedValue }
}
