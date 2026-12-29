import Foundation
import SQLite3

private let sqliteTransient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)

final class ResumeDatabase {
    private var database: OpaquePointer?
    let url: URL

    init(url: URL) throws {
        self.url = url
        let flags = SQLITE_OPEN_READWRITE | SQLITE_OPEN_CREATE | SQLITE_OPEN_FULLMUTEX
        let result = sqlite3_open_v2(url.path, &database, flags, nil)
        guard result == SQLITE_OK, database != nil else {
            let message = database.map { String(cString: sqlite3_errmsg($0)) } ?? "无法打开数据库"
            if let database {
                sqlite3_close(database)
            }
            throw ResumeError.database(message)
        }

        sqlite3_busy_timeout(database, 3000)
        try execute("PRAGMA foreign_keys = ON")
        try execute("PRAGMA journal_mode = WAL")
        try migrate()
    }

    deinit {
        if let database {
            sqlite3_close(database)
        }
    }

    private func migrate() throws {
        try execute("""
        CREATE TABLE IF NOT EXISTS materials (
            id TEXT PRIMARY KEY,
            type TEXT NOT NULL,
            title TEXT NOT NULL,
            content TEXT NOT NULL,
            fields_json TEXT NOT NULL,
            tags_json TEXT NOT NULL,
            attachments_json TEXT NOT NULL,
            created_at REAL NOT NULL,
            updated_at REAL NOT NULL
        )
        """)

        try execute("""
        CREATE TABLE IF NOT EXISTS drafts (
            id TEXT PRIMARY KEY,
            title TEXT NOT NULL,
            jd TEXT NOT NULL,
            template_id TEXT NOT NULL,
            tex_source TEXT NOT NULL,
            pdf_path TEXT NOT NULL,
            updated_at REAL NOT NULL
        )
        """)

        try execute("""
        CREATE TABLE IF NOT EXISTS settings (
            key TEXT PRIMARY KEY,
            value TEXT NOT NULL
        )
        """)
    }

    private func execute(_ sql: String) throws {
        var errorMessage: UnsafeMutablePointer<CChar>?
        let result = sqlite3_exec(database, sql, nil, nil, &errorMessage)
        if result != SQLITE_OK {
            let message = errorMessage.map { String(cString: $0) } ?? String(cString: sqlite3_errmsg(database))
            if let errorMessage {
                sqlite3_free(errorMessage)
            }
            throw ResumeError.database(message)
        }
    }

    func transaction(_ operation: () throws -> Void) throws {
        try execute("BEGIN IMMEDIATE")
        do {
            try operation()
            try execute("COMMIT")
        } catch {
            try? execute("ROLLBACK")
            throw error
        }
    }

    private func prepare(_ sql: String) throws -> OpaquePointer {
        var statement: OpaquePointer?
        let result = sqlite3_prepare_v2(database, sql, -1, &statement, nil)
        guard result == SQLITE_OK, let statement else {
            throw ResumeError.database(String(cString: sqlite3_errmsg(database)))
        }
        return statement
    }

    private func bind(_ value: String, at index: Int32, in statement: OpaquePointer) {
        sqlite3_bind_text(statement, index, value, -1, sqliteTransient)
    }

    private func decodeJSON<T: Decodable>(_ text: String, as type: T.Type) throws -> T {
        guard let data = text.data(using: .utf8) else {
            throw ResumeError.database("数据库中的 JSON 不是 UTF-8")
        }
        do {
            return try JSONDecoder().decode(T.self, from: data)
        } catch {
            throw ResumeError.database("数据库中的 JSON 无法解析：\(error.localizedDescription)")
        }
    }

    private func encodeJSON<T: Encodable>(_ value: T) throws -> String {
        do {
            let data = try JSONEncoder().encode(value)
            guard let text = String(data: data, encoding: .utf8) else {
                throw ResumeError.database("JSON 不是 UTF-8")
            }
            return text
        } catch let error as ResumeError {
            throw error
        } catch {
            throw ResumeError.database("JSON 编码失败：\(error.localizedDescription)")
        }
    }

    private func material(from statement: OpaquePointer) throws -> Material {
        let id = columnText(statement, 0)
        let type = columnText(statement, 1)
        let title = columnText(statement, 2)
        let content = columnText(statement, 3)
        let fieldsJSON = columnText(statement, 4)
        let tagsJSON = columnText(statement, 5)
        let attachmentsJSON = columnText(statement, 6)
        let createdAt = Date(timeIntervalSince1970: sqlite3_column_double(statement, 7))
        let updatedAt = Date(timeIntervalSince1970: sqlite3_column_double(statement, 8))

        return Material(
            id: id,
            type: type,
            title: title,
            content: content,
            fields: try decodeJSON(fieldsJSON, as: [String: JSONValue].self),
            tags: try decodeJSON(tagsJSON, as: [String].self),
            attachments: try decodeJSON(attachmentsJSON, as: [String].self),
            createdAt: createdAt,
            updatedAt: updatedAt
        )
    }

    private func columnText(_ statement: OpaquePointer, _ index: Int32) -> String {
        guard let value = sqlite3_column_text(statement, index) else { return "" }
        return String(cString: value)
    }

    func allMaterials() throws -> [Material] {
        let statement = try prepare("""
        SELECT id, type, title, content, fields_json, tags_json, attachments_json, created_at, updated_at
        FROM materials
        ORDER BY updated_at DESC, title COLLATE NOCASE ASC
        """)
        defer { sqlite3_finalize(statement) }

        var materials: [Material] = []
        while true {
            let result = sqlite3_step(statement)
            if result == SQLITE_ROW {
                materials.append(try material(from: statement))
            } else if result == SQLITE_DONE {
                break
            } else {
                throw ResumeError.database(String(cString: sqlite3_errmsg(database)))
            }
        }
        return materials
    }

    func material(id: String) throws -> Material? {
        let statement = try prepare("""
        SELECT id, type, title, content, fields_json, tags_json, attachments_json, created_at, updated_at
        FROM materials
        WHERE id = ?
        """)
        defer { sqlite3_finalize(statement) }
        bind(id, at: 1, in: statement)

        let result = sqlite3_step(statement)
        if result == SQLITE_ROW {
            return try material(from: statement)
        }
        if result == SQLITE_DONE {
            return nil
        }
        throw ResumeError.database(String(cString: sqlite3_errmsg(database)))
    }

    func upsert(material: Material) throws {
        let statement = try prepare("""
        INSERT INTO materials (
            id, type, title, content, fields_json, tags_json, attachments_json, created_at, updated_at
        ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)
        ON CONFLICT(id) DO UPDATE SET
            type = excluded.type,
            title = excluded.title,
            content = excluded.content,
            fields_json = excluded.fields_json,
            tags_json = excluded.tags_json,
            attachments_json = excluded.attachments_json,
            updated_at = excluded.updated_at
        """)
        defer { sqlite3_finalize(statement) }

        bind(material.id, at: 1, in: statement)
        bind(material.type, at: 2, in: statement)
        bind(material.title, at: 3, in: statement)
        bind(material.content, at: 4, in: statement)
        bind(try encodeJSON(material.fields), at: 5, in: statement)
        bind(try encodeJSON(material.tags), at: 6, in: statement)
        bind(try encodeJSON(material.attachments), at: 7, in: statement)
        sqlite3_bind_double(statement, 8, (material.createdAt ?? Date()).timeIntervalSince1970)
        sqlite3_bind_double(statement, 9, (material.updatedAt ?? Date()).timeIntervalSince1970)

        let result = sqlite3_step(statement)
        guard result == SQLITE_DONE else {
            throw ResumeError.database(String(cString: sqlite3_errmsg(database)))
        }
    }

    func deleteMaterial(id: String) throws -> Bool {
        let statement = try prepare("DELETE FROM materials WHERE id = ?")
        defer { sqlite3_finalize(statement) }
        bind(id, at: 1, in: statement)
        let result = sqlite3_step(statement)
        guard result == SQLITE_DONE else {
            throw ResumeError.database(String(cString: sqlite3_errmsg(database)))
        }
        return sqlite3_changes(database) > 0
    }

    func replaceMaterials(_ materials: [Material]) throws {
        try transaction {
            try execute("DELETE FROM materials")
            for material in materials {
                try upsert(material: material)
            }
        }
    }

    func insertMaterials(_ materials: [Material]) throws {
        try transaction {
            for material in materials {
                try upsert(material: material)
            }
        }
    }

    func allDrafts() throws -> [ResumeDraft] {
        let statement = try prepare("""
        SELECT id, title, jd, template_id, tex_source, pdf_path, updated_at
        FROM drafts
        ORDER BY updated_at DESC, id ASC
        """)
        defer { sqlite3_finalize(statement) }

        var drafts: [ResumeDraft] = []
        while true {
            let result = sqlite3_step(statement)
            if result == SQLITE_ROW {
                drafts.append(draft(from: statement))
            } else if result == SQLITE_DONE {
                break
            } else {
                throw ResumeError.database(String(cString: sqlite3_errmsg(database)))
            }
        }
        return drafts
    }

    func draft(id: String) throws -> ResumeDraft? {
        let statement = try prepare("""
        SELECT id, title, jd, template_id, tex_source, pdf_path, updated_at
        FROM drafts
        WHERE id = ?
        """)
        defer { sqlite3_finalize(statement) }
        bind(id, at: 1, in: statement)

        let result = sqlite3_step(statement)
        if result == SQLITE_ROW {
            return draft(from: statement)
        }
        if result == SQLITE_DONE {
            return nil
        }
        throw ResumeError.database(String(cString: sqlite3_errmsg(database)))
    }

    private func draft(from statement: OpaquePointer) -> ResumeDraft {
        ResumeDraft(
            id: columnText(statement, 0),
            title: columnText(statement, 1),
            jd: columnText(statement, 2),
            templateID: columnText(statement, 3),
            texSource: columnText(statement, 4),
            pdfPath: columnText(statement, 5),
            updatedAt: Date(timeIntervalSince1970: sqlite3_column_double(statement, 6))
        )
    }

    func deleteDraft(id: String) throws -> Bool {
        let statement = try prepare("DELETE FROM drafts WHERE id = ?")
        defer { sqlite3_finalize(statement) }
        bind(id, at: 1, in: statement)
        let result = sqlite3_step(statement)
        guard result == SQLITE_DONE else {
            throw ResumeError.database(String(cString: sqlite3_errmsg(database)))
        }
        return sqlite3_changes(database) > 0
    }

    func saveDraft(_ draft: ResumeDraft) throws {
        let statement = try prepare("""
        INSERT INTO drafts (id, title, jd, template_id, tex_source, pdf_path, updated_at)
        VALUES (?, ?, ?, ?, ?, ?, ?)
        ON CONFLICT(id) DO UPDATE SET
            title = excluded.title,
            jd = excluded.jd,
            template_id = excluded.template_id,
            tex_source = excluded.tex_source,
            pdf_path = excluded.pdf_path,
            updated_at = excluded.updated_at
        """)
        defer { sqlite3_finalize(statement) }

        bind(draft.id, at: 1, in: statement)
        bind(draft.title, at: 2, in: statement)
        bind(draft.jd, at: 3, in: statement)
        bind(draft.templateID, at: 4, in: statement)
        bind(draft.texSource, at: 5, in: statement)
        bind(draft.pdfPath, at: 6, in: statement)
        sqlite3_bind_double(statement, 7, draft.updatedAt.timeIntervalSince1970)

        let result = sqlite3_step(statement)
        guard result == SQLITE_DONE else {
            throw ResumeError.database(String(cString: sqlite3_errmsg(database)))
        }
    }

    func setting(_ key: String) throws -> String? {
        let statement = try prepare("SELECT value FROM settings WHERE key = ?")
        defer { sqlite3_finalize(statement) }
        bind(key, at: 1, in: statement)

        let result = sqlite3_step(statement)
        if result == SQLITE_ROW {
            return columnText(statement, 0)
        }
        if result == SQLITE_DONE {
            return nil
        }
        throw ResumeError.database(String(cString: sqlite3_errmsg(database)))
    }

    func setSetting(_ key: String, value: String) throws {
        let statement = try prepare("""
        INSERT INTO settings (key, value) VALUES (?, ?)
        ON CONFLICT(key) DO UPDATE SET value = excluded.value
        """)
        defer { sqlite3_finalize(statement) }
        bind(key, at: 1, in: statement)
        bind(value, at: 2, in: statement)
        let result = sqlite3_step(statement)
        guard result == SQLITE_DONE else {
            throw ResumeError.database(String(cString: sqlite3_errmsg(database)))
        }
    }
}
