/// Value of `kern.memorystatus_vm_pressure_level`.
public enum MemoryPressure: Sendable, Equatable {
    case normal, warning, critical

    /// 1, 2 and 4 map to normal, warning and critical; anything else is unknown (`nil`).
    public init?(sysctlValue: Int32) {
        switch sysctlValue {
        case 1: self = .normal
        case 2: self = .warning
        case 4: self = .critical
        default: return nil
        }
    }
}
