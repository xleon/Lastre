import Darwin
import Foundation

/// What one pass over a process contributes to the totals.
public struct ProcessSample: Equatable, Sendable {
    /// `ri_user_time + ri_system_time`, in Mach ticks (see `Timebase`).
    public var cpuTicks: UInt64
    /// `ri_phys_footprint`: the "Memory" column of Activity Monitor.
    public var footprint: UInt64
    /// `ri_proc_start_abstime`; tells two processes that reuse a pid apart.
    public var startTime: UInt64
    /// The process responsible for this one (the app that spawned a helper), or the pid itself.
    public var responsible: pid_t

    public init(cpuTicks: UInt64, footprint: UInt64, startTime: UInt64, responsible: pid_t) {
        self.cpuTicks = cpuTicks
        self.footprint = footprint
        self.startTime = startTime
        self.responsible = responsible
    }
}

/// Every readable process at one instant.
public struct ProcessSnapshot: Equatable, Sendable {
    /// `CLOCK_UPTIME_RAW`, in nanoseconds.
    public var time: UInt64
    /// Processes that exist but refused to be read (`EPERM`: daemons of other users).
    public var denied: Int
    public var samples: [pid_t: ProcessSample]

    public init(time: UInt64, denied: Int, samples: [pid_t: ProcessSample]) {
        self.time = time
        self.denied = denied
        self.samples = samples
    }
}

/// Mach ticks to nanoseconds: `ns = ticks * numer / denom` (125/3 on Apple silicon).
public struct Timebase: Equatable, Sendable {
    public var numer: UInt64
    public var denom: UInt64

    public init(numer: UInt64, denom: UInt64) {
        self.numer = numer
        self.denom = denom
    }

    public static let current: Timebase = {
        var info = mach_timebase_info_data_t()
        mach_timebase_info(&info)
        return Timebase(numer: UInt64(info.numer), denom: UInt64(max(info.denom, 1)))
    }()

    public func nanoseconds(_ ticks: UInt64) -> Double {
        Double(ticks) * Double(numer) / Double(denom)
    }
}

/// Reads every process with `proc_listpids` + `proc_pid_rusage`; no root needed.
/// A full pass takes about 2 ms.
public struct ProcessReader: Sendable {
    private typealias ResponsibleFunction = @convention(c) (pid_t) -> pid_t

    /// `responsibility_get_pid_responsible_for_pid` is a private symbol: it is looked up with
    /// `dlsym` and, if it's missing, every process is its own responsible.
    private let responsibleFor: ResponsibleFunction?

    public init() {
        if let symbol = dlsym(UnsafeMutableRawPointer(bitPattern: -2), "responsibility_get_pid_responsible_for_pid") {
            responsibleFor = unsafeBitCast(symbol, to: ResponsibleFunction.self)
        } else {
            responsibleFor = nil
        }
    }

    public func snapshot() -> ProcessSnapshot {
        let time = clock_gettime_nsec_np(CLOCK_UPTIME_RAW)
        var samples: [pid_t: ProcessSample] = [:]
        var denied = 0

        for pid in allPIDs() where pid > 0 {
            var info = rusage_info_v4()
            let result = withUnsafeMutablePointer(to: &info) { pointer in
                pointer.withMemoryRebound(to: rusage_info_t?.self, capacity: 1) {
                    proc_pid_rusage(pid, RUSAGE_INFO_V4, $0)
                }
            }
            if result != 0 {
                if errno == EPERM { denied += 1 }
                continue
            }
            var responsible = responsibleFor?(pid) ?? pid
            if responsible <= 0 { responsible = pid }
            samples[pid] = ProcessSample(
                cpuTicks: info.ri_user_time &+ info.ri_system_time,
                footprint: info.ri_phys_footprint,
                startTime: info.ri_proc_start_abstime,
                responsible: responsible
            )
        }
        return ProcessSnapshot(time: time, denied: denied, samples: samples)
    }

    /// The executable and working directory of every process whose path can be read: not those that
    /// ended, nor those whose binary no longer exists.
    public func runningProcesses() -> [RunningProcess] {
        allPIDs().compactMap { pid in
            guard pid > 0, let path = AppIdentity.executablePath(pid: pid) else { return nil }
            return RunningProcess(executable: URL(filePath: path), workingDirectory: Self.workingDirectory(of: pid))
        }
    }

    private static func workingDirectory(of pid: pid_t) -> URL? {
        var info = proc_vnodepathinfo()
        let size = Int32(MemoryLayout<proc_vnodepathinfo>.size)
        guard proc_pidinfo(pid, PROC_PIDVNODEPATHINFO, 0, &info, size) == size else { return nil }
        let path = withUnsafeBytes(of: info.pvi_cdir.vip_path) { String(decoding: $0.prefix { $0 != 0 }, as: UTF8.self) }
        return path.isEmpty ? nil : URL(filePath: path, directoryHint: .isDirectory)
    }

    private func allPIDs() -> [pid_t] {
        let needed = proc_listpids(UInt32(PROC_ALL_PIDS), 0, nil, 0)
        guard needed > 0 else { return [] }
        // Room for processes spawned between the two calls.
        var pids = [pid_t](repeating: 0, count: Int(needed) / MemoryLayout<pid_t>.size + 32)
        let written = proc_listpids(UInt32(PROC_ALL_PIDS), 0, &pids, Int32(pids.count * MemoryLayout<pid_t>.size))
        guard written > 0 else { return [] }
        return Array(pids.prefix(Int(written) / MemoryLayout<pid_t>.size))
    }
}
