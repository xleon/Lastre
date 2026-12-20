import Foundation

/// Reads the cumulative energy counters of the IOReport "Energy Model" group.
///
/// `libIOReport` is private: it is opened with `dlopen` and its functions resolved with `dlsym`, so nothing links
/// against it. `init?()` is `nil` when the library, a symbol or the subscription is missing.
/// Not thread-safe; the client owns it inside an actor.
public final class IOReportEnergyReader {
    private typealias CopyChannelsInGroup = @convention(c) (CFString, CFString?, UInt64, UInt64, UInt64) -> Unmanaged<CFMutableDictionary>?
    private typealias CreateSubscription = @convention(c) (
        UnsafeRawPointer?, CFMutableDictionary, UnsafeMutablePointer<Unmanaged<CFMutableDictionary>?>, UInt64, CFTypeRef?
    ) -> UnsafeRawPointer?
    private typealias CreateSamples = @convention(c) (UnsafeRawPointer, CFMutableDictionary, CFTypeRef?) -> Unmanaged<CFDictionary>?
    private typealias ChannelString = @convention(c) (CFDictionary) -> Unmanaged<CFString>?
    private typealias IntegerValue = @convention(c) (CFDictionary, Int32) -> Int64

    private let createSamples: CreateSamples
    private let channelName: ChannelString
    private let unitLabel: ChannelString
    private let integerValue: IntegerValue
    private let subscription: UnsafeRawPointer
    private let subscribed: CFMutableDictionary

    public init?() {
        guard let library = dlopen("/usr/lib/libIOReport.dylib", RTLD_NOW),
            let copyChannels = PrivateSymbols.symbol("IOReportCopyChannelsInGroup", as: CopyChannelsInGroup.self, handle: library),
            let createSubscription = PrivateSymbols.symbol("IOReportCreateSubscription", as: CreateSubscription.self, handle: library),
            let samples = PrivateSymbols.symbol("IOReportCreateSamples", as: CreateSamples.self, handle: library),
            let name = PrivateSymbols.symbol("IOReportChannelGetChannelName", as: ChannelString.self, handle: library),
            let unit = PrivateSymbols.symbol("IOReportChannelGetUnitLabel", as: ChannelString.self, handle: library),
            let value = PrivateSymbols.symbol("IOReportSimpleGetIntegerValue", as: IntegerValue.self, handle: library),
            let channels = copyChannels("Energy Model" as CFString, nil, 0, 0, 0)?.takeRetainedValue()
        else { return nil }
        var subbed: Unmanaged<CFMutableDictionary>?
        guard let subscription = createSubscription(nil, channels, &subbed, 0, nil),
            let subscribed = subbed?.takeRetainedValue()
        else { return nil }
        createSamples = samples
        channelName = name
        unitLabel = unit
        integerValue = value
        self.subscription = subscription
        self.subscribed = subscribed
    }

    /// Joules per channel. Channels in a unit other than mJ, µJ or nJ are dropped.
    public func sample() -> EnergySample? {
        guard let snapshot = createSamples(subscription, subscribed, nil)?.takeRetainedValue(),
            let channels = (snapshot as NSDictionary)["IOReportChannels"] as? [CFDictionary]
        else { return nil }
        var joules: [String: Double] = [:]
        for channel in channels {
            guard let name = channelName(channel)?.takeUnretainedValue() as String?,
                let unit = unitLabel(channel)?.takeUnretainedValue() as String?,
                let value = PowerSummary.joules(Double(integerValue(channel, 0)), unit: unit)
            else { continue }
            joules[name] = value
        }
        return EnergySample(joules: joules, uptimeNanos: clock_gettime_nsec_np(CLOCK_MONOTONIC_RAW))
    }
}
