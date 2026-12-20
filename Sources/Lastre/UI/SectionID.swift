/// The popover sections, in the order of docs/DESIGN.md ("Top to bottom order").
enum SectionID: String, CaseIterable, Identifiable {
    case header, cpu, gpu, memory, network, wifi, storage, batteryThermal
    case topApps, power, developer, claude, footer

    var id: String { rawValue }
}
