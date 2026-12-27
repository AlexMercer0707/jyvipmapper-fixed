import Foundation

class PlistPatcher {
    struct Target {
        let path: String
        let label: String
    }

    // 越狱 + TrollStore 环境可能的 daemon 配置路径，按顺序尝试
    static var paths: [Target] {
        var list: [Target] = []
        let bases = [
            "/var/mobile/Library/Preferences",
            "/var/rootfs/var/mobile/Library/Preferences",
            "/var/jb/var/mobile/Library/Preferences",
            "/var/containers/Shared/SystemGroup/systemgroup.com.apple.lockdownmodedatamigration.com/Library/Preferences"
        ]
        for base in bases {
            list.append(Target(path: base + "/com.zjx.ldysdaemon.plist", label: base))
        }
        return list
    }

    /// 读取 daemon 配置；读不到返回空字典
    static func readDaemonPrefs() -> [String: Any] {
        for target in paths {
            if let dict = NSDictionary(contentsOfFile: target.path) as? [String: Any] {
                return dict
            }
        }
        return [:]
    }

    /// 写入 VIP 字段；返回 (成功?, 命中路径, 错误描述)
    static func patchDaemonPrefs(token: String = "fake_token_123456") -> (Bool, String, String) {
        var lastErr = "未找到可用路径"
        for target in paths {
            let path = target.path
            if !FileManager.default.fileExists(atPath: path) { continue }
            guard let dict = NSMutableDictionary(contentsOfFile: path) else {
                lastErr = "存在但无法解析: \(path)"
                continue
            }
            dict["userType"] = "VIP"
            dict["expireTime"] = "2099-12-31 23:59:59"
            dict["expireTimeString"] = "2099-12-31"
            dict["loginToken"] = token
            dict["username"] = "VIP_USER"
            dict["activationCode"] = "MAPPED"
            // 直接覆盖写（不用 atomically，避免临时文件替换被沙盒挡住）
            if NSDictionary(dictionary: dict).write(toFile: path, atomically: false) {
                // 通知 cfprefsd 丢弃缓存：iOS 不允许 App 调 killall，用 SIGTERM 打 cfprefsd
                DarwinNotifier.signalByName("cfprefsd")
                return (true, path, "")
            } else {
                lastErr = "写入失败(权限或沙盒限制): \(path)"
            }
        }
        return (false, "", lastErr)
    }

    /// 把读到的 daemon 配置写到 App 自己的 Documents 里，方便通过 Filza 查看
    static func dumpCandidates() -> [String] {
        var out: [String] = []
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first
        for t in paths {
            let exists = FileManager.default.fileExists(atPath: t.path)
            out.append("\(exists ? "EXIST" : "----") \(t.path)")
            if exists, let d = NSDictionary(contentsOfFile: t.path) {
                out.append("     keys: " + (d.allKeys.map { "\($0)" }.sorted().joined(separator: ", ")))
            }
        }
        if let docs = docs {
            let u = docs.appendingPathComponent("jyvip_diag.txt")
            try? out.joined(separator: "\n").write(to: u, atomically: true, encoding: .utf8)
            out.append("diag -> \(u.path)")
        }
        return out
    }

    static func fileExists(_ path: String) -> Bool {
        FileManager.default.fileExists(atPath: path)
    }
}
