/// The popover sections, in the order of docs/DESIGN.md ("Top to bottom order").
public enum SectionID: String, CaseIterable, Identifiable, Sendable {
    case header, claude, codex, cpu, gpu, memory, network, wifi, storage, disk
    /// Stored as "batteryThermal" in `hiddenSections` since before the thermal state left the row.
    case battery = "batteryThermal"
    case power, developer, topApps, footer

    public var id: String { rawValue }

    /// The header and footer always show; every other section can be hidden in Settings.
    public var isHideable: Bool { self != .header && self != .footer }
}
