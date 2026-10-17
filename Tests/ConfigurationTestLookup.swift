import AppKit

enum ConfigurationTestLookup {
    static func views(in view: NSView) -> [NSView] { [view] + view.subviews.flatMap { views(in: $0) } }
    static func find<T: NSView>(_ type: T.Type, in view: NSView, id: String) -> T? {
        views(in: view).first { $0 is T && $0.identifier?.rawValue == id } as? T
    }
}
