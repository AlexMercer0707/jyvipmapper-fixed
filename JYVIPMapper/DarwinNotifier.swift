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

    /// 清理并拉起 daemon（需要越狱环境；失败会把错误写进日志）
    static func restartDaemon() -> String {
        let out = shell("/usr/bin/killall -9 ldysdaemon 2>&1; /bin/launchctl kickstart -k system/com.zjx.ldysdaemon 2>&1; /bin/launchctl kickstart -k system/com.zjx.ldysdaemon.xpc 2>&1")
        return out.isEmpty ? "已执行重启命令" : out
    }

    /// 直接运行 shell；用 C 的 popen 实现，iOS 上 Foundation.Process 不可用
    @discardableResult
    static func shell(_ command: String) -> String {
        guard let fp = popen(command, "r") else { return "popen failed" }
        var out = ""
        var buf = [CChar](repeating: 0, count: 4096)
        while fgets(&buf, Int32(buf.count), fp) != nil {
            out += String(cString: buf)
        }
        pclose(fp)
        return out.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

