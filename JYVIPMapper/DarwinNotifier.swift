import Foundation
import Darwin

class DarwinNotifier {
    static func postVIPState() -> [String] {
        let center = CFNotificationCenterGetDarwinNotifyCenter()
        let names = [
            "com.zjx.ldysdaemon.state.changed",
            "com.zjx.ldysdaemon.vip.changed",
            "com.zjx.springboard.message"
        ]
        var done: [String] = []
        for n in names {
            let name = CFNotificationName(n as CFString)
            CFNotificationCenterPostNotification(center, name, nil, nil, true)
            done.append(n)
        }
        return done
    }

    static func postReloadDaemon() -> [String] {
        let center = CFNotificationCenterGetDarwinNotifyCenter()
        let names = [
            "com.zjx.ldysdaemon.xpc.server",
            "com.zjx.ldysdaemon.reloadBackboard"
        ]
        var done: [String] = []
        for n in names {
            let name = CFNotificationName(n as CFString)
            CFNotificationCenterPostNotification(center, name, nil, nil, true)
            done.append(n)
        }
        return done
    }

    /// 当前可见的全部进程 pid。iOS 的 libproc 头文件不在公开 SDK 里，
    /// 这里直接用 sysctl(KERN_PROC) 读 kinfo_proc 表，只依赖 Darwin 模块。
    static func allPids() -> [pid_t] {
        var mib: [Int32] = [CTL_KERN, KERN_PROC, KERN_PROC_ALL, 0]
        var size = 0
        // 第一次只取长度
        if sysctl(&mib, UInt32(mib.count), nil, &size, nil, 0) != 0 || size <= 0 {
            return []
        }
        let count = size / MemoryLayout<kinfo_proc>.stride
        var procs = [kinfo_proc](repeating: kinfo_proc(), count: count + 8)
        size = procs.count * MemoryLayout<kinfo_proc>.stride
        if sysctl(&mib, UInt32(mib.count), &procs, &size, nil, 0) != 0 {
            return []
        }
        let n = size / MemoryLayout<kinfo_proc>.stride
        var pids: [pid_t] = []
        pids.reserveCapacity(n)
        for i in 0..<n {
            let pid = procs[i].kp_proc.p_pid
            if pid > 1 { pids.append(pid) }
        }
        return pids
    }

    /// 按进程名（kinfo_proc 里的 comm，16 字节）给命中进程发 SIGTERM，返回命中列表
    static func signalByName(_ keyword: String) -> [String] {
        var hit: [String] = []
        var mib: [Int32] = [CTL_KERN, KERN_PROC, KERN_PROC_ALL, 0]
        var size = 0
        if sysctl(&mib, UInt32(mib.count), nil, &size, nil, 0) != 0 || size <= 0 { return hit }
        let count = size / MemoryLayout<kinfo_proc>.stride
        var procs = [kinfo_proc](repeating: kinfo_proc(), count: count + 8)
        size = procs.count * MemoryLayout<kinfo_proc>.stride
        if sysctl(&mib, UInt32(mib.count), &procs, &size, nil, 0) != 0 { return hit }
        let n = size / MemoryLayout<kinfo_proc>.stride
        for i in 0..<n {
            let pid = procs[i].kp_proc.p_pid
            if pid <= 1 { continue }
            // p_comm 是固定长度 C 字符数组（16 字节）
            let name = withUnsafeBytes(of: procs[i].kp_proc.p_comm) { raw -> String in
                let bytes = raw.prefix { $0 != 0 }
                return String(decoding: bytes, as: UTF8.self)
            }
            if name.contains(keyword) {
                hit.append("\(name)(\(pid))")
                _ = kill(pid, SIGTERM)
            }
        }
        return hit
    }

    /// 给 daemon 发 SIGTERM，让 launchd 按 KeepAlive 重新拉起。
    /// iOS 不允许 App fork/exec 子进程（popen/NSTask 都不可用），只能走信号这条正路。
    static func restartDaemon() -> String {
        let found = signalByName("ldysdaemon")
        if found.isEmpty {
            return "未发现 ldysdaemon 进程（可能名字不同或没在跑）"
        }
        return "已向 \(found.joined(separator: ", ")) 发送 SIGTERM，等待 launchd 拉起"
    }
}
