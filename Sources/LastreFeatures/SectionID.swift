/// The popover sections, in the order of docs/DESIGN.md ("Top to bottom order").
public enum SectionID: String, CaseIterable, Identifiable, Sendable {
    case header, cpu, gpu, memory, network, wifi, storage, batteryThermal
    case topApps, power, developer, claude, footer

    public var id: String { rawValue }

    /// The header and footer always show; every other section can be hidden in Settings.
    public var isHideable: Bool { self != .header && self != .footer }
}
