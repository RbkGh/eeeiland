import Foundation

/// Loads a private framework with dlopen and resolves symbols with dlsym.
/// The handle stays open for the lifetime of the object.
public final class PrivateSymbols {
    private let handle: UnsafeMutableRawPointer

    public init?(path: String) {
        guard let h = dlopen(path, RTLD_LAZY) else { return nil }
        handle = h
    }

    deinit { dlclose(handle) }

    /// `T` must be a `@convention(c)` function type.
    public func function<T>(_ name: String, as type: T.Type) -> T? {
        guard let sym = dlsym(handle, name) else { return nil }
        return unsafeBitCast(sym, to: type)
    }
}
