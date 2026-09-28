import Foundation
import Darwin

struct ResourceProcess: Identifiable, Equatable {
    let id: Int32
    let name: String
    let cpu: String
    let memory: String
}

struct ComputerStatusSnapshot: Equatable {
    let wifiStatus: String
    let wifiSpeed: String
    let bluetoothStatus: String
    let batteryStatus: String
    let batteryEstimate: String
    let activeUser: String
    let topProcesses: [ResourceProcess]
    let updatedAt: Date

    static func current() -> ComputerStatusSnapshot {
#if APP_STORE_BUILD
        let wifi = ""
        let bluetooth = ""
        let battery = ""
        let processes = ""
#else
        let wifi = commandOutput("/usr/sbin/system_profiler", arguments: ["SPAirPortDataType"])
        let bluetooth = commandOutput("/usr/sbin/system_profiler", arguments: ["SPBluetoothDataType"])
        let battery = commandOutput("/usr/bin/pmset", arguments: ["-g", "batt"])
        // ps gives a stable resident-memory value in KB, which is clearer than
        // the humanized MEM column from top and lets us rank actual RAM users.
        let processes = commandOutput("/bin/ps", arguments: ["-axo", "pid=,comm=,%cpu=,rss="])
#endif

        let wifiSpeed = firstValue(in: wifi, labels: ["Transmit Rate", "Tx Rate"])
        let wifiState = firstValue(in: wifi, labels: ["Status", "State"])
        let connectedBluetooth = bluetooth.components(separatedBy: "Connected: Yes").count - 1
        let batteryLine = battery.split(separator: "\n").dropFirst().first.map(String.init) ?? "Battery status unavailable"
        let estimate = firstMatch(in: battery, pattern: #";\s*([^;\n]+?)\s+(remaining|until full)"#) ?? "Estimate unavailable"
        let top = parseProcesses(processes)

        return ComputerStatusSnapshot(
            wifiStatus: wifiState ?? (wifi.isEmpty ? "Wi-Fi details unavailable" : "Wi-Fi detected"),
            wifiSpeed: wifiSpeed ?? "Link speed unavailable",
            bluetoothStatus: connectedBluetooth > 0 ? "\(connectedBluetooth) connected device\(connectedBluetooth == 1 ? "" : "s")" : "No connected Bluetooth devices reported",
            batteryStatus: batteryLine.trimmingCharacters(in: .whitespacesAndNewlines),
            batteryEstimate: estimate,
            activeUser: NSUserName(),
            topProcesses: top,
            updatedAt: Date()
        )
    }

    private static func commandOutput(_ path: String, arguments: [String]) -> String {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: path)
        process.arguments = arguments
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = Pipe()
        do {
            try process.run()
            process.waitUntilExit()
            guard process.terminationStatus == 0 else { return "" }
            return String(data: pipe.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
        } catch {
            return ""
        }
    }

    private static func firstValue(in text: String, labels: [String]) -> String? {
        for label in labels {
            let escapedLabel = NSRegularExpression.escapedPattern(for: label)
            if let value = firstMatch(in: text, pattern: "(?m)^\\s*" + escapedLabel + "\\s*:\\s*(.+)$") {
                return value.trimmingCharacters(in: .whitespacesAndNewlines)
            }
        }
        return nil
    }

    private static func firstMatch(in text: String, pattern: String) -> String? {
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return nil }
        let range = NSRange(text.startIndex..<text.endIndex, in: text)
        guard let match = regex.firstMatch(in: text, range: range), match.numberOfRanges > 1,
              let valueRange = Range(match.range(at: 1), in: text) else { return nil }
        return String(text[valueRange]).trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func parseProcesses(_ text: String) -> [ResourceProcess] {
        text.split(separator: "\n").compactMap { line in
            let fields = line.split(maxSplits: 3, whereSeparator: { $0 == " " || $0 == "\t" }).map(String.init)
            guard fields.count >= 4,
                  let pid = Int32(fields[0]), pid > 0,
                  let cpu = Double(fields[2]),
                  let residentKB = UInt64(fields[3]) else { return nil }
            let memory = ByteCountFormatter.string(fromByteCount: Int64(residentKB * 1024), countStyle: .memory)
            return ResourceProcess(id: pid, name: fields[1], cpu: String(format: "%.1f%%", cpu), memory: memory)
        }
        .sorted { left, right in
            memoryBytes(from: left.memory) > memoryBytes(from: right.memory)
        }
        .prefix(8)
        .map { $0 }
    }

    private static func memoryBytes(from label: String) -> Int64 {
        let parts = label.split(separator: " ")
        guard let number = parts.first.flatMap({ Double($0) }) else { return 0 }
        let unit = parts.dropFirst().first?.lowercased() ?? "b"
        let multiplier: Double
        if unit.hasPrefix("gb") { multiplier = 1024 * 1024 * 1024 }
        else if unit.hasPrefix("mb") { multiplier = 1024 * 1024 }
        else if unit.hasPrefix("kb") { multiplier = 1024 }
        else { multiplier = 1 }
        return Int64(number * multiplier)
    }
}

struct SystemHealthSnapshot: Equatable {
    let usedMemory: UInt64
    let availableMemory: UInt64
    let totalMemory: UInt64
    let thermalState: ProcessInfo.ThermalState
    let updatedAt: Date

    static func current() -> SystemHealthSnapshot {
        let total = ProcessInfo.processInfo.physicalMemory
        let available = availableMemoryBytes()
        return SystemHealthSnapshot(
            usedMemory: total > available ? total - available : 0,
            availableMemory: available,
            totalMemory: total,
            thermalState: ProcessInfo.processInfo.thermalState,
            updatedAt: Date()
        )
    }

    var availableLabel: String { ByteCountFormatter.string(fromByteCount: Int64(availableMemory), countStyle: .memory) }
    var usedLabel: String { ByteCountFormatter.string(fromByteCount: Int64(usedMemory), countStyle: .memory) }
    var totalLabel: String { ByteCountFormatter.string(fromByteCount: Int64(totalMemory), countStyle: .memory) }

    // RAM alone cannot predict temperature. This is a conservative working
    // budget for an optional local model, not a guarantee or a hard limit.
    var conservativeModelBudget: String {
        let budget = min(availableMemory / 2, totalMemory / 4)
        return ByteCountFormatter.string(fromByteCount: Int64(budget), countStyle: .memory)
    }

    var thermalLabel: String {
        switch thermalState {
        case .nominal: return "Nominal"
        case .fair: return "Warm"
        case .serious: return "High thermal pressure"
        case .critical: return "Critical thermal pressure"
        @unknown default: return "Unknown"
        }
    }

    var thermalColorName: String {
        switch thermalState {
        case .nominal: return "green"
        case .fair: return "orange"
        case .serious, .critical: return "red"
        @unknown default: return "secondary"
        }
    }

    var canStartHeavyLocalModelWork: Bool {
        thermalState != .serious && thermalState != .critical && availableMemory >= 512 * 1024 * 1024
    }

    var guidance: String {
        switch thermalState {
        case .nominal:
            return "RAM is not a temperature limit. Jarvis will keep checking thermal pressure while local work runs."
        case .fair:
            return "The Mac is warm. Jarvis will keep prompts short and avoid unnecessary heavy work."
        case .serious, .critical:
            return "The Mac reports high thermal pressure. Jarvis will pause heavy local-model work until it cools."
        @unknown default:
            return "Thermal status is unavailable; Jarvis will use conservative local-model limits."
        }
    }

    private static func availableMemoryBytes() -> UInt64 {
        var stats = vm_statistics64()
        var count = mach_msg_type_number_t(MemoryLayout<vm_statistics64_data_t>.size / MemoryLayout<integer_t>.size)
        let result = withUnsafeMutablePointer(to: &stats) { pointer in
            pointer.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { rebound in
                host_statistics64(mach_host_self(), HOST_VM_INFO64, rebound, &count)
            }
        }
        guard result == KERN_SUCCESS else { return 0 }
        let pageSize = UInt64(vm_kernel_page_size)
        let free = UInt64(stats.free_count)
        let inactive = UInt64(stats.inactive_count)
        let speculative = UInt64(stats.speculative_count)
        return (free + inactive + speculative) * pageSize
    }
}
