import Foundation

/// Private functions of the IOKit HID event system, loaded lazily with `dlsym`.
///
/// Nothing links against them: if Apple removes one, `shared` is `nil`, the temperatures are
/// hidden and the app keeps launching.
/// Every reference is an opaque pointer; the `Create`/`Copy` functions return +1 objects.
struct PrivateSymbols: Sendable {
    typealias CreateClient = @convention(c) (CFAllocator?) -> UnsafeRawPointer?
    typealias SetMatching = @convention(c) (UnsafeRawPointer, CFDictionary) -> Int32
    typealias CopyServices = @convention(c) (UnsafeRawPointer) -> Unmanaged<CFArray>?
    typealias CopyEvent = @convention(c) (UnsafeRawPointer, Int64, Int32, Int64) -> UnsafeRawPointer?
    typealias CopyProperty = @convention(c) (UnsafeRawPointer, CFString) -> Unmanaged<CFTypeRef>?
    typealias GetFloatValue = @convention(c) (UnsafeRawPointer, Int32) -> Double

    let createClient: CreateClient
    let setMatching: SetMatching
    let copyServices: CopyServices
    let copyEvent: CopyEvent
    let copyProperty: CopyProperty
    let getFloatValue: GetFloatValue

    /// `nil` when any of the symbols is missing.
    static let shared: PrivateSymbols? = PrivateSymbols()

    private init?() {
        guard let create = Self.symbol("IOHIDEventSystemClientCreate", as: CreateClient.self),
            let matching = Self.symbol("IOHIDEventSystemClientSetMatching", as: SetMatching.self),
            let services = Self.symbol("IOHIDEventSystemClientCopyServices", as: CopyServices.self),
            let event = Self.symbol("IOHIDServiceClientCopyEvent", as: CopyEvent.self),
            let property = Self.symbol("IOHIDServiceClientCopyProperty", as: CopyProperty.self),
            let value = Self.symbol("IOHIDEventGetFloatValue", as: GetFloatValue.self)
        else { return nil }
        createClient = create
        setMatching = matching
        copyServices = services
        copyEvent = event
        copyProperty = property
        getFloatValue = value
    }

    /// `handle` defaults to `RTLD_DEFAULT`.
    static func symbol<T>(
        _ name: String, as type: T.Type, handle: UnsafeMutableRawPointer? = UnsafeMutableRawPointer(bitPattern: -2)
    ) -> T? {
        guard let pointer = dlsym(handle, name) else { return nil }
        return unsafeBitCast(pointer, to: type)
    }
}
