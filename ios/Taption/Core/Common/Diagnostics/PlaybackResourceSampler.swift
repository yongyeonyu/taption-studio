import Darwin
import Foundation

nonisolated struct PlaybackResourceSample: Equatable, Sendable {
    let memoryBytes: Int
    let availableMemoryBytes: Int
    let processRSSBytes: Int
    let processVirtualBytes: Int
    let processCPUPercent: Double

    var availableMemoryRatio: Double {
        ratio(availableMemoryBytes, memoryBytes)
    }

    var processResidentRatio: Double {
        ratio(processRSSBytes, memoryBytes)
    }

    var pressureStage: String {
        Self.pressureStage(
            availableMemoryBytes: availableMemoryBytes,
            availableMemoryRatio: availableMemoryRatio,
            processResidentRatio: processResidentRatio
        )
    }

    static func pressureStage(
        availableMemoryBytes: Int,
        availableMemoryRatio: Double,
        processResidentRatio: Double
    ) -> String {
        let availableGiB = Double(max(0, availableMemoryBytes)) / 1_073_741_824.0
        let hasAvailableMemoryMeasurement =
            availableMemoryBytes > 0 && availableMemoryRatio > 0
        // `host_statistics64` reports reclaimable system pages, not the
        // process's iOS jetsam headroom. The previous desktop-sized absolute
        // thresholds classified an 8 GB iPad with 1.6 GB still available and a
        // ~340 MB Taption RSS as warning/critical. The adaptive governor then
        // could purge warm waveform caches and rebuild them without a kernel
        // critical-pressure event.
        //
        // Keep this periodic sample conservative and device-scaled. Real iOS
        // pressure remains authoritative through DispatchSource memory-pressure
        // events and UIApplication.didReceiveMemoryWarningNotification.
        if (
            hasAvailableMemoryMeasurement
                && (availableMemoryRatio <= 0.03 || availableGiB <= 0.25)
        ) || processResidentRatio >= 0.50 {
            return "critical"
        }
        if (
            hasAvailableMemoryMeasurement
                && (availableMemoryRatio <= 0.075 || availableGiB <= 0.50)
        ) || processResidentRatio >= 0.35 {
            return "warning"
        }
        return "normal"
    }

    private func ratio(_ numerator: Int, _ denominator: Int) -> Double {
        guard denominator > 0 else { return 0 }
        return max(0, min(1, Double(max(0, numerator)) / Double(denominator)))
    }
}

nonisolated enum PlaybackResourceSampler {
    static func sample() -> PlaybackResourceSample {
        sample(includeThreadCPU: true)
    }

    static func memoryOnlySample() -> PlaybackResourceSample {
        sample(includeThreadCPU: false)
    }

    private static func sample(includeThreadCPU: Bool) -> PlaybackResourceSample {
        let memoryBytes = intBytes(ProcessInfo.processInfo.physicalMemory)
        let availableBytes = availableMemoryBytes(physicalMemoryBytes: UInt64(max(0, memoryBytes)))
        let process = processMemorySnapshot()
        return PlaybackResourceSample(
            memoryBytes: memoryBytes,
            availableMemoryBytes: intBytes(availableBytes),
            processRSSBytes: intBytes(process.rssBytes),
            processVirtualBytes: intBytes(process.virtualBytes),
            processCPUPercent: includeThreadCPU ? processCPUPercent() : 0
        )
    }

    private struct ProcessMemorySnapshot {
        let rssBytes: UInt64
        let virtualBytes: UInt64
    }

    private static func availableMemoryBytes(physicalMemoryBytes: UInt64) -> UInt64 {
        var pageSize: vm_size_t = 0
        let host = mach_host_self()
        if host_page_size(host, &pageSize) != KERN_SUCCESS || pageSize == 0 {
            pageSize = 4096
        }

        var stats = vm_statistics64_data_t()
        var count = mach_msg_type_number_t(
            MemoryLayout<vm_statistics64_data_t>.stride / MemoryLayout<integer_t>.stride
        )
        let status = withUnsafeMutablePointer(to: &stats) { pointer in
            pointer.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { rebound in
                host_statistics64(host, HOST_VM_INFO64, rebound, &count)
            }
        }
        guard status == KERN_SUCCESS else {
            return 0
        }

        let page = UInt64(pageSize)
        let freeBytes = UInt64(stats.free_count) * page
        let speculativeBytes = UInt64(stats.speculative_count) * page
        let inactiveBytes = UInt64(stats.inactive_count) * page
        let available = freeBytes + speculativeBytes + inactiveBytes / 2
        return physicalMemoryBytes > 0 ? min(physicalMemoryBytes, available) : available
    }

    private static func processMemorySnapshot() -> ProcessMemorySnapshot {
        var info = task_basic_info_data_t()
        var count = mach_msg_type_number_t(
            MemoryLayout<task_basic_info_data_t>.stride / MemoryLayout<natural_t>.stride
        )
        let status = withUnsafeMutablePointer(to: &info) { pointer in
            pointer.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { rebound in
                task_info(mach_task_self_, task_flavor_t(TASK_BASIC_INFO), rebound, &count)
            }
        }
        guard status == KERN_SUCCESS else {
            return ProcessMemorySnapshot(rssBytes: 0, virtualBytes: 0)
        }
        return ProcessMemorySnapshot(
            rssBytes: UInt64(info.resident_size),
            virtualBytes: UInt64(info.virtual_size)
        )
    }

    private static func processCPUPercent() -> Double {
        var threadList: thread_act_array_t?
        var threadCount = mach_msg_type_number_t(0)
        let result = task_threads(mach_task_self_, &threadList, &threadCount)
        guard result == KERN_SUCCESS, let threadList else {
            return 0
        }
        defer {
            let size = vm_size_t(Int(threadCount) * MemoryLayout<thread_t>.stride)
            vm_deallocate(mach_task_self_, vm_address_t(UInt(bitPattern: threadList)), size)
        }

        var total = 0.0
        for index in 0..<Int(threadCount) {
            var info = thread_basic_info_data_t()
            var count = mach_msg_type_number_t(THREAD_INFO_MAX)
            let status = withUnsafeMutablePointer(to: &info) { pointer in
                pointer.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { rebound in
                    thread_info(threadList[index], thread_flavor_t(THREAD_BASIC_INFO), rebound, &count)
                }
            }
            guard status == KERN_SUCCESS, (info.flags & TH_FLAGS_IDLE) == 0 else {
                continue
            }
            total += Double(info.cpu_usage) / Double(TH_USAGE_SCALE) * 100.0
        }
        return (max(0, total) * 10).rounded() / 10
    }

    private static func intBytes(_ value: UInt64) -> Int {
        value > UInt64(Int.max) ? Int.max : Int(value)
    }
}
