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

    /// 按进程名发 SIGTERM（越狱环境下通常能打到 daemon / cfprefsd）
    static func signalByName(_ keyword: String) -> [String] {
        var hit: [String] = []
        let count = proc_listpids(UInt32(PROC_ALL_PIDS), 0, nil, 0)
        guard count > 0 else { return hit }
        let n = Int(count) / MemoryLayout<pid_t>.size
        var pids = [pid_t](repeating: 0, count: n)
        let got = proc_listpids(UInt32(PROC_ALL_PIDS), 0, &pids, Int32(n * MemoryLayout<pid_t>.size))
        let cnt = Int(got) / MemoryLayout<pid_t>.size
        for i in 0..<cnt {
            let pid = pids[i]
            if pid <= 1 { continue }
            var buf = [CChar](repeating: 0, count: 256)
            let len = proc_name(pid, &buf, UInt32(buf.count))
            if len <= 0 { continue }
            let name = String(cString: buf)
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
        var found: [String] = []
        let count = proc_listpids(UInt32(PROC_ALL_PIDS), 0, nil, 0)
        guard count > 0 else { return "proc_listpids 失败" }
        let n = Int(count) / MemoryLayout<pid_t>.size
        var pids = [pid_t](repeating: 0, count: n)
        let got = proc_listpids(UInt32(PROC_ALL_PIDS), 0, &pids, Int32(n * MemoryLayout<pid_t>.size))
        let cnt = Int(got) / MemoryLayout<pid_t>.size
        for i in 0..<cnt {
            let pid = pids[i]
            if pid <= 1 { continue }
            var buf = [CChar](repeating: 0, count: 256)
            let len = proc_name(pid, &buf, UInt32(buf.count))
            if len <= 0 { continue }
            let name = String(cString: buf)
            if name.contains("ldysdaemon") {
                found.append("\(name)(\(pid))")
                _ = kill(pid, SIGTERM)
            }
        }
        if found.isEmpty {
            return "未发现 ldysdaemon 进程（可能名字不同或没在跑）"
        }
        return "已向 \(found.joined(separator: ", ")) 发送 SIGTERM，等待 launchd 拉起"
    }
}
