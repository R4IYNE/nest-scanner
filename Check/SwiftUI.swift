// Stand-ins for the SwiftUI that App/ uses. See Apple.swift.
@_exported import Apple
@_exported import Combine

// MARK: state

@propertyWrapper public struct Binding<T> { public init() {}; public var wrappedValue: T { get { fatalError() } nonmutating set {} }; public var projectedValue: Binding<T> { self } }
@dynamicMemberLookup public struct Bindings<O> {
    public subscript<T>(dynamicMember k: ReferenceWritableKeyPath<O, T>) -> Binding<T> { Binding() }
}
@MainActor @propertyWrapper public struct State<T> {
    public init(wrappedValue: T) {}
    public var wrappedValue: T { get { fatalError() } nonmutating set {} }
    public var projectedValue: Binding<T> { Binding() }
}
extension State { public init<U>() where T == U? { self.init(wrappedValue: nil) } }
@MainActor @propertyWrapper public struct StateObject<O: ObservableObject> {
    public init(wrappedValue: @autoclosure @escaping () -> O) {}
    public var wrappedValue: O { fatalError() }
}
@MainActor @propertyWrapper public struct EnvironmentObject<O: ObservableObject> {
    public init() {}
    public var wrappedValue: O { fatalError() }
    public var projectedValue: Bindings<O> { Bindings() }
}
public struct DismissAction { @MainActor public func callAsFunction() {} }
public struct EnvironmentValues { public var dismiss: DismissAction { DismissAction() }; public var isEnabled: Bool { true } }
@propertyWrapper public struct Environment<T> { public init(_: KeyPath<EnvironmentValues, T>) {}; public var wrappedValue: T { fatalError() } }

// MARK: views

@MainActor public protocol View { associatedtype Body: View; @ViewBuilder var body: Body { get } }
extension Never: View { public var body: Never { fatalError() } }
public protocol Leaf: View where Body == Never {}
extension Leaf { public var body: Never { fatalError() } }
public struct Any1: Leaf { nonisolated init() {} }
public struct EmptyView: Leaf { nonisolated public init() {} }
extension Optional: View where Wrapped: View { public var body: Never { fatalError() } }
public struct Tuple<each V: View>: Leaf { nonisolated init() {} }
public struct Either<A: View, B: View>: Leaf { nonisolated init() {} }
@resultBuilder public enum ViewBuilder {
    public static func buildExpression<V: View>(_ v: V) -> V { v }
    public static func buildBlock() -> EmptyView { EmptyView() }
    public static func buildBlock<V: View>(_ v: V) -> V { v }
    @_disfavoredOverload public static func buildBlock<each V: View>(_: repeat each V) -> Tuple<repeat each V> { Tuple() }
    public static func buildIf<V: View>(_ v: V?) -> V? { v }
    public static func buildEither<A: View, B: View>(first: A) -> Either<A, B> { Either() }
    public static func buildEither<A: View, B: View>(second: B) -> Either<A, B> { Either() }
}
public enum HorizontalAlignment { case leading, center, trailing }
public enum VerticalAlignment { case top, center, bottom, firstTextBaseline }
public struct Alignment { public static let leading = Alignment(), center = Alignment(), bottom = Alignment() }
public struct VStack<C: View>: Leaf { public init(alignment: HorizontalAlignment = .center, spacing: CGFloat? = nil, @ViewBuilder content: () -> C) {} }
public struct HStack<C: View>: Leaf { public init(alignment: VerticalAlignment = .center, spacing: CGFloat? = nil, @ViewBuilder content: () -> C) {} }
public struct ZStack<C: View>: Leaf { public init(alignment: Alignment = .center, @ViewBuilder content: () -> C) {} }
public struct Group<C: View>: Leaf { public init(@ViewBuilder content: () -> C) {} }
public struct ScrollView<C: View>: Leaf { public init(@ViewBuilder content: () -> C) {} }
public struct ForEach<D: RandomAccessCollection, C: View>: Leaf where D.Element: Identifiable { public init(_: D, @ViewBuilder content: @escaping (D.Element) -> C) {} }
public struct GeometryProxy { public var size: CGSize { .zero } }
public struct GeometryReader<C: View>: Leaf { public init(@ViewBuilder content: @escaping (GeometryProxy) -> C) {} }
public struct Spacer: Leaf { public init() {} }
public struct Text: Leaf {
    public init(_: String) {}
    public func bold() -> Text { self }
    public func font(_: Font?) -> Text { self }
}
public struct Image: Leaf { public init(systemName: String) {} }
public struct Label: Leaf { public init(_: String, systemImage: String) {} }
public struct TextField: Leaf { public init(_: String, text: Binding<String>) {} }
public struct ProgressView: Leaf { public init() {}; public init(_: String) {} }
public struct ButtonRole { public static let cancel = ButtonRole(), destructive = ButtonRole() }
public struct Button<L: View>: Leaf { public init(action: @escaping @MainActor () -> Void, @ViewBuilder label: () -> L) {} }
extension Button where L == Text {
    public init(_: String, action: @escaping @MainActor () -> Void) {}
    public init(_: String, role: ButtonRole?, action: @escaping @MainActor () -> Void) {}
}
public struct Menu<L: View, C: View>: Leaf { public init(@ViewBuilder content: () -> C, @ViewBuilder label: () -> L) {} }

// MARK: looks

public struct Font {
    public enum Design { case monospaced }
    public enum TextStyle { case body, caption, footnote, title }
    public static let headline = Font(), largeTitle = Font(), title = Font(), callout = Font(), footnote = Font()
    public static func system(_: TextStyle, design: Design? = nil) -> Font { Font() }
    public func bold() -> Font { self }
}
public protocol ShapeStyle {}
public struct Color: ShapeStyle, Leaf { nonisolated public init(_: UIColor) {}; public static let black = Color(.clear); public func opacity(_: Double) -> Color { self } }
public struct HierarchicalShapeStyle: ShapeStyle {}
extension ShapeStyle where Self == Color { public static var black: Color { Color(.clear) }; public static var white: Color { Color(.clear) } }
extension ShapeStyle where Self == HierarchicalShapeStyle { public static var secondary: HierarchicalShapeStyle { HierarchicalShapeStyle() } }
public struct StrokeStyle { public init(lineWidth: CGFloat = 1, dash: [CGFloat] = []) {} }
public protocol Shape: View {}
extension Shape {
    public func fill<S: ShapeStyle>(_: S) -> some View { Any1() }
    public func stroke<S: ShapeStyle>(_: S, lineWidth: CGFloat = 1) -> some View { Any1() }
    public func stroke<S: ShapeStyle>(_: S, style: StrokeStyle) -> some View { Any1() }
}
public struct RoundedRectangle: Shape, Leaf { nonisolated public init(cornerRadius: CGFloat) {} }
public struct Capsule: Shape, Leaf { nonisolated public init() {} }
public struct Circle: Shape, Leaf { nonisolated public init() {} }
public struct Rectangle: Shape, Leaf { nonisolated public init() {} }
extension Shape where Self == Capsule { public static var capsule: Capsule { Capsule() } }

public struct ModifiedContent: Leaf { nonisolated init() {} }
@MainActor public protocol ViewModifier { associatedtype Body: View; typealias Content = ModifiedContent; @ViewBuilder func body(content: Content) -> Body }
public struct ButtonStyleConfiguration { public var label: Any1 { Any1() }; public var isPressed: Bool { false } }
@MainActor public protocol ButtonStyle { associatedtype Body: View; typealias Configuration = ButtonStyleConfiguration; @ViewBuilder func makeBody(configuration: Configuration) -> Body }
public struct PlainButtonStyle: ButtonStyle { nonisolated init() {}; public func makeBody(configuration: Configuration) -> some View { configuration.label } }
extension ButtonStyle where Self == PlainButtonStyle { public static var plain: PlainButtonStyle { PlainButtonStyle() } }

public enum ColorScheme { case dark, light }
public enum Visibility { case automatic, visible, hidden }
public struct Edge { public enum Set { case horizontal, vertical, all } }
public enum UIKeyboardType { case numbersAndPunctuation, numberPad }
public struct TextInputAutocapitalization { public static var never: TextInputAutocapitalization { TextInputAutocapitalization() } }
public struct Animation { public static func easeOut(duration: Double) -> Animation { Animation() } }

extension View {
    public func font(_: Font?) -> some View { Any1() }
    public func foregroundStyle<S: ShapeStyle>(_: S) -> some View { Any1() }
    public func padding(_: CGFloat) -> some View { Any1() }
    public func padding(_: Edge.Set = .all, _: CGFloat? = nil) -> some View { Any1() }
    public func frame(width: CGFloat? = nil, height: CGFloat? = nil, alignment: Alignment = .center) -> some View { Any1() }
    public func frame(minWidth: CGFloat? = nil, idealWidth: CGFloat? = nil, maxWidth: CGFloat? = nil, minHeight: CGFloat? = nil,
                      idealHeight: CGFloat? = nil, maxHeight: CGFloat? = nil, alignment: Alignment = .center) -> some View { Any1() }
    public func background<S: ShapeStyle>(_: S) -> some View { Any1() }
    public func background<S: ShapeStyle, T: Shape>(_: S, in: T) -> some View { Any1() }
    public func overlay<V: View>(_: V) -> some View { Any1() }
    public func shadow(color: Color, radius: CGFloat) -> some View { Any1() }
    public func animation<V: Equatable>(_: Animation?, value: V) -> some View { Any1() }
    public func ignoresSafeArea() -> some View { Any1() }
    public func allowsHitTesting(_: Bool) -> some View { Any1() }
    public func contentShape<S: Shape>(_: S) -> some View { Any1() }
    public func disabled(_: Bool) -> some View { Any1() }
    public func tint(_: Color?) -> some View { Any1() }
    public func preferredColorScheme(_: ColorScheme?) -> some View { Any1() }
    public func keyboardType(_: UIKeyboardType) -> some View { Any1() }
    public func textInputAutocapitalization(_: TextInputAutocapitalization?) -> some View { Any1() }
    public func autocorrectionDisabled(_: Bool = true) -> some View { Any1() }
    public func accessibilityLabel(_: String) -> some View { Any1() }
    public func interactiveDismissDisabled(_: Bool = true) -> some View { Any1() }
    public func buttonStyle<S: ButtonStyle>(_: S) -> some View { Any1() }
    public func modifier<M: ViewModifier>(_: M) -> some View { Any1() }
    public func environmentObject<O: ObservableObject>(_: O) -> some View { Any1() }
    public func task(_: @escaping @MainActor () async -> Void) -> some View { Any1() }
    public func onChange<V: Equatable>(of: V, initial: Bool = false, _: @escaping (V, V) -> Void) -> some View { Any1() }
    public func sheet<C: View>(isPresented: Binding<Bool>, onDismiss: (() -> Void)? = nil, @ViewBuilder content: @escaping () -> C) -> some View { Any1() }
    public func fullScreenCover<C: View>(isPresented: Binding<Bool>, onDismiss: (() -> Void)? = nil, @ViewBuilder content: @escaping () -> C) -> some View { Any1() }
    public func fullScreenCover<I: Identifiable, C: View>(item: Binding<I?>, onDismiss: (() -> Void)? = nil, @ViewBuilder content: @escaping (I) -> C) -> some View { Any1() }
    public func confirmationDialog<A: View>(_: String, isPresented: Binding<Bool>, titleVisibility: Visibility = .automatic, @ViewBuilder actions: () -> A) -> some View { Any1() }
    public func confirmationDialog<A: View, M: View>(_: String, isPresented: Binding<Bool>, titleVisibility: Visibility = .automatic,
                                                     @ViewBuilder actions: () -> A, @ViewBuilder message: () -> M) -> some View { Any1() }
}

@MainActor public protocol UIViewRepresentable: View where Body == Never {
    associatedtype UIViewType: UIView
    associatedtype Coordinator = Void
    typealias Context = UIViewRepresentableContext<Self>
    func makeUIView(context: Context) -> UIViewType
    func updateUIView(_ uiView: UIViewType, context: Context)
    func makeCoordinator() -> Coordinator
}
extension UIViewRepresentable { public var body: Never { fatalError() } }
extension UIViewRepresentable where Coordinator == Void { public func makeCoordinator() {} }
public struct UIViewRepresentableContext<R: UIViewRepresentable> { public var coordinator: R.Coordinator { fatalError() } }

// MARK: app

@MainActor public protocol Scene { associatedtype Body: Scene; @SceneBuilder var body: Body { get } }
extension Never: Scene {}
@resultBuilder public enum SceneBuilder { public static func buildBlock<S: Scene>(_ s: S) -> S { s } }
public struct WindowGroup<C: View>: Scene { public init(@ViewBuilder content: () -> C) {}; public var body: Never { fatalError() } }
@MainActor public protocol App { associatedtype Body: Scene; @SceneBuilder var body: Body { get }; init() }
extension App { public static func main() {} }
@MainActor @propertyWrapper public struct UIApplicationDelegateAdaptor<D: NSObject & UIApplicationDelegate> {
    public init(_: D.Type = D.self) {}
    public var wrappedValue: D { fatalError() }
}
