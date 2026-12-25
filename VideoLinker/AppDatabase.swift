import Foundation
import GRDB

// MARK: - 数据库
//
// 浏览器需要的持久化都放在 SQLite 里：脚本 / 脚本存储值 / 网页历史 / 书签 / 主页快捷方式。
// 升级只搬一次（meta 表里打标记），且搬之前先把旧的 UserDefaults 整包备份成文件。

enum AppDB {
    static let fileName = "videolinker.sqlite"

    /// Application Support/VideoLinker/ —— 不进 iCloud 备份冲突，也不对用户可见
    static let directory: URL = {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return base.appendingPathComponent("VideoLinker", isDirectory: true)
    }()

    static var fileURL: URL { directory.appendingPathComponent(fileName) }

    /// 懒加载：第一次被访问时建库、建表、跑迁移、搬旧数据
    static let queue: DatabaseQueue? = open()

    static var isReady: Bool { queue != nil }

    static var schemaVersion: String {
        guard let version = read({ db in try String.fetchOne(db, sql: "SELECT value FROM meta WHERE key = 'schema.version'") })
        else { return "未初始化" }
        return version ?? "v1"
    }

    private static func open() -> DatabaseQueue? {
        do {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)

            var config = Configuration()
            config.label = "VideoLinker"
            config.foreignKeysEnabled = true

            let queue = try DatabaseQueue(path: fileURL.path, configuration: config)
            try migrator.migrate(queue)
            LegacyImporter.run(on: queue)
            return queue
        } catch {
            print("[AppDB] 打开数据库失败，回落到旧存储：\(error)")
            return nil
        }
    }

    // MARK: 迁移

    static let migrator: DatabaseMigrator = {
        var migrator = DatabaseMigrator()
        migrator.eraseDatabaseOnSchemaChange = false

        migrator.registerMigration("v1") { db in
            try db.execute(sql: """
                CREATE TABLE IF NOT EXISTS script (
                    id TEXT PRIMARY KEY NOT NULL,
                    name TEXT NOT NULL,
                    matches TEXT NOT NULL,
                    code TEXT NOT NULL,
                    enabled INTEGER NOT NULL,
                    documentStart INTEGER NOT NULL,
                    updatedAt DOUBLE NOT NULL,
                    position INTEGER NOT NULL
                );

                CREATE TABLE IF NOT EXISTS scriptValue (
                    scriptID TEXT NOT NULL,
                    key TEXT NOT NULL,
                    value TEXT NOT NULL,
                    PRIMARY KEY (scriptID, key)
                );

                CREATE TABLE IF NOT EXISTS webVisit (
                    id TEXT PRIMARY KEY NOT NULL,
                    title TEXT NOT NULL,
                    url TEXT NOT NULL,
                    visitedAt DOUBLE NOT NULL
                );
                CREATE INDEX IF NOT EXISTS webVisit_time ON webVisit(visitedAt DESC);

                CREATE TABLE IF NOT EXISTS bookmark (
                    id TEXT PRIMARY KEY NOT NULL,
                    title TEXT NOT NULL,
                    url TEXT NOT NULL,
                    addedAt DOUBLE NOT NULL
                );

                CREATE TABLE IF NOT EXISTS shortcut (
                    id TEXT PRIMARY KEY NOT NULL,
                    title TEXT NOT NULL,
                    url TEXT NOT NULL,
                    colorIndex INTEGER NOT NULL,
                    addedAt DOUBLE NOT NULL,
                    position INTEGER NOT NULL
                );

                CREATE TABLE IF NOT EXISTS meta (
                    key TEXT PRIMARY KEY NOT NULL,
                    value TEXT NOT NULL
                );
                """)

            try db.execute(sql: "INSERT OR REPLACE INTO meta (key, value) VALUES ('schema.version', 'v1')")
        }

        migrator.registerMigration("v5") { db in
            try db.execute(sql: "ALTER TABLE script ADD COLUMN sourceURL TEXT NOT NULL DEFAULT ''")
            try db.execute(sql: "ALTER TABLE script ADD COLUMN version TEXT NOT NULL DEFAULT ''")
            try db.execute(sql: "INSERT OR REPLACE INTO meta (key, value) VALUES ('schema.version', 'v5')")
        }

        return migrator
    }()

    // MARK: 读写

    /// 读失败返回 nil，调用方据此回落到旧存储
    static func read<T>(_ body: (Database) throws -> T) -> T? {
        guard let queue = AppDB.queue else { return nil }
        do {
            return try queue.read(body)
        } catch {
            print("[AppDB] 读失败：\(error)")
            return nil
        }
    }

    @discardableResult
    static func write(_ body: (Database) throws -> Void) -> Bool {
        guard let queue = AppDB.queue else { return false }
        do {
            try queue.write(body)
            return true
        } catch {
            print("[AppDB] 写失败：\(error)")
            return false
        }
    }

    static func count(_ table: String) -> Int {
        read { db in try Int.fetchOne(db, sql: "SELECT COUNT(*) FROM \(table)") ?? 0 } ?? 0
    }

    // MARK: meta

    static func meta(_ key: String) -> String? {
        read { db in try String.fetchOne(db, sql: "SELECT value FROM meta WHERE key = ?", arguments: [key]) } ?? nil
    }

    static func setMeta(_ key: String, _ value: String) {
        write { db in
            try db.execute(sql: "INSERT OR REPLACE INTO meta (key, value) VALUES (?, ?)", arguments: [key, value])
        }
    }
}

// MARK: - 旧数据搬迁

enum LegacyImporter {
    static let scriptKey = "userscripts.v1"
    static let scriptValueKey = "userscript.values.v1"
    static let visitKey = "browser.history.v1"
    static let bookmarkKey = "browser.bookmarks.v1"
    static let shortcutKey = "browser.shortcuts.v1"

    private static let flagKey = "legacy.import.v1"

    static func run(on queue: DatabaseQueue) {
        let done = (try? queue.read { db in
            try String.fetchOne(db, sql: "SELECT value FROM meta WHERE key = ?", arguments: [flagKey])
        }) ?? nil
        guard done != "1" else { return }

        backupDefaults()

        let defaults = UserDefaults.standard
        let scripts = decode([Userscript].self, from: defaults.data(forKey: scriptKey)) ?? []
        let visits = decode([WebVisit].self, from: defaults.data(forKey: visitKey)) ?? []
        let bookmarks = decode([Bookmark].self, from: defaults.data(forKey: bookmarkKey)) ?? []
        let shortcuts = decode([Shortcut].self, from: defaults.data(forKey: shortcutKey)) ?? []
        let scriptValues: [String: [String: Any]] = {
            guard let data = defaults.data(forKey: scriptValueKey),
                  let object = try? JSONSerialization.jsonObject(with: data),
                  let map = object as? [String: [String: Any]] else { return [:] }
            return map
        }()

        do {
            try queue.write { db in
                let hasScript = (try Int.fetchOne(db, sql: "SELECT COUNT(*) FROM script") ?? 0) > 0
                if !hasScript {
                    for (index, script) in scripts.enumerated() {
                        let matches = encode(script.matches) ?? "[]"
                        try db.execute(
                            sql: """
                                INSERT OR REPLACE INTO script
                                (id, name, matches, code, enabled, documentStart, updatedAt, position)
                                VALUES (?, ?, ?, ?, ?, ?, ?, ?)
                                """,
                            arguments: [
                                script.id.uuidString, script.name, matches, script.code,
                                script.enabled ? 1 : 0, script.documentStart ? 1 : 0,
                                script.updatedAt.timeIntervalSince1970, index
                            ]
                        )
                    }
                }

                let hasVisit = (try Int.fetchOne(db, sql: "SELECT COUNT(*) FROM webVisit") ?? 0) > 0
                if !hasVisit {
                    for visit in visits {
                        try db.execute(
                            sql: "INSERT OR REPLACE INTO webVisit (id, title, url, visitedAt) VALUES (?, ?, ?, ?)",
                            arguments: [visit.id.uuidString, visit.title, visit.url, visit.date.timeIntervalSince1970]
                        )
                    }
                }

                let hasBookmark = (try Int.fetchOne(db, sql: "SELECT COUNT(*) FROM bookmark") ?? 0) > 0
                if !hasBookmark {
                    for bookmark in bookmarks {
                        try db.execute(
                            sql: "INSERT OR REPLACE INTO bookmark (id, title, url, addedAt) VALUES (?, ?, ?, ?)",
                            arguments: [bookmark.id.uuidString, bookmark.title, bookmark.url, bookmark.addedAt.timeIntervalSince1970]
                        )
                    }
                }

                let hasShortcut = (try Int.fetchOne(db, sql: "SELECT COUNT(*) FROM shortcut") ?? 0) > 0
                if !hasShortcut {
                    for (order, shortcut) in shortcuts.enumerated() {
                        try db.execute(
                            sql: """
                                INSERT OR REPLACE INTO shortcut (id, title, url, colorIndex, addedAt, position)
                                VALUES (?, ?, ?, ?, ?, ?)
                                """,
                            arguments: [
                                shortcut.id.uuidString, shortcut.title, shortcut.url,
                                shortcut.colorIndex, shortcut.addedAt.timeIntervalSince1970, order
                            ]
                        )
                    }
                }

                let hasValue = (try Int.fetchOne(db, sql: "SELECT COUNT(*) FROM scriptValue") ?? 0) > 0
                if !hasValue {
                    for (scope, values) in scriptValues {
                        for (key, raw) in values {
                            guard let text = jsonString(raw) else { continue }
                            try db.execute(
                                sql: "INSERT OR REPLACE INTO scriptValue (scriptID, key, value) VALUES (?, ?, ?)",
                                arguments: [scope, key, text]
                            )
                        }
                    }
                }

                try db.execute(sql: "INSERT OR REPLACE INTO meta (key, value) VALUES (?, ?)", arguments: [flagKey, "1"])
            }
            print("[AppDB] 旧数据搬迁完成：\(scripts.count) 个脚本")
        } catch {
            print("[AppDB] 旧数据搬迁失败：\(error)")
        }
    }

    private static func backupDefaults() {
        let defaults = UserDefaults.standard
        let keys = [scriptKey, scriptValueKey, visitKey, bookmarkKey, shortcutKey]
        var dump: [String: String] = [:]
        for key in keys {
            guard let data = defaults.data(forKey: key) else { continue }
            dump[key] = data.base64EncodedString()
        }
        guard !dump.isEmpty else { return }

        let formatter = DateFormatter()
        formatter.dateFormat = "yyyyMMdd-HHmmss"
        let name = "legacy-backup-\(formatter.string(from: Date())).json"
        let url = AppDB.directory.appendingPathComponent(name)
        if let data = try? JSONSerialization.data(withJSONObject: dump, options: [.prettyPrinted]) {
            try? data.write(to: url)
        }
    }

    static func decode<T: Decodable>(_ type: T.Type, from data: Data?) -> T? {
        guard let data else { return nil }
        return try? JSONDecoder().decode(type, from: data)
    }

    static func encode<T: Encodable>(_ value: T) -> String? {
        guard let data = try? JSONEncoder().encode(value) else { return nil }
        return String(data: data, encoding: .utf8)
    }

    private static func jsonString(_ value: Any) -> String? {
        guard JSONSerialization.isValidJSONObject(value) else { return nil }
        guard let data = try? JSONSerialization.data(withJSONObject: value) else { return nil }
        return String(data: data, encoding: .utf8)
    }
}
