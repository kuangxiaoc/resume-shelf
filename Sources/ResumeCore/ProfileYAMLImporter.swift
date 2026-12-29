import Foundation

public struct ImportSummary: Codable, Sendable {
    public let imported: Int
    public let types: [String: Int]
    public let attachmentsCopied: Int
    public let replaced: Bool

    public init(imported: Int, types: [String: Int], attachmentsCopied: Int, replaced: Bool) {
        self.imported = imported
        self.types = types
        self.attachmentsCopied = attachmentsCopied
        self.replaced = replaced
    }
}

public extension ResumeWorkspace {
    func importProfileYAML(
        at fileURL: URL,
        replaceExisting: Bool = false
    ) throws -> ImportSummary {
        let expanded = (fileURL.path as NSString).expandingTildeInPath
        let currentDirectory = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
        let source = URL(fileURLWithPath: expanded, relativeTo: currentDirectory)
            .standardizedFileURL
        var isDirectory: ObjCBool = false
        guard FileManager.default.fileExists(atPath: source.path, isDirectory: &isDirectory),
              !isDirectory.boolValue else {
            throw ResumeError.invalidInput("YAML 文件不存在：\(source.path)")
        }

        let text = try String(contentsOf: source, encoding: .utf8)
        var parser = try SimpleYAMLParser(text)
        let document = try parser.parse()
        guard case .object(let profile) = document else {
            throw ResumeError.invalidInput("profile.yaml 顶层必须是对象")
        }

        let database = try ResumeDatabase(url: paths.databaseURL)
        let existingCount = try database.allMaterials().count
        if existingCount > 0 && !replaceExisting {
            throw ResumeError.invalidInput(
                "素材库已有 \(existingCount) 条素材。请先换用空数据库，或使用 --replace 一次性替换。"
            )
        }

        var mapper = ProfileMaterialMapper(
            paths: paths,
            sourceDirectory: source.deletingLastPathComponent()
        )
        let materials = try mapper.map(profile)

        if replaceExisting {
            try database.replaceMaterials(materials)
        } else {
            try database.insertMaterials(materials)
        }

        return ImportSummary(
            imported: materials.count,
            types: mapper.typeCounts,
            attachmentsCopied: mapper.attachmentsCopied,
            replaced: replaceExisting
        )
    }
}

private struct ProfileMaterialMapper {
    let paths: AppPaths
    let sourceDirectory: URL

    private var usedIDs = Set<String>()
    private var counters: [String: Int] = [:]
    private var attachmentCache: [String: String] = [:]
    private(set) var typeCounts: [String: Int] = [:]
    private(set) var attachmentsCopied = 0

    private static let knownTopLevelKeys: Set<String> = [
        "meta",
        "summary",
        "education",
        "experience",
        "projects",
        "skills",
        "awards",
        "open_source",
        "publications",
        "extras",
        "attachments"
    ]

    init(paths: AppPaths, sourceDirectory: URL) {
        self.paths = paths
        self.sourceDirectory = sourceDirectory
    }

    mutating func map(_ profile: [String: JSONValue]) throws -> [Material] {
        var materials: [Material] = []

        if case .object(let meta)? = profile["meta"] {
            let title = meta["name"]?.stringValue ?? "个人信息"
            var attachments: [String] = []
            if let photo = meta["photo"]?.stringValue,
               let copied = try copyAttachment(named: photo, preferAttachmentsFolder: false) {
                attachments.append(copied)
            }
            materials.append(
                add(
                    candidateID: "profile",
                    prefix: "profile",
                    type: "profile",
                    title: title,
                    content: "",
                    fields: meta,
                    tags: ["profile"],
                    attachments: attachments
                )
            )
        } else if let meta = profile["meta"] {
            materials.append(mapUnknownEntry(section: "profile", value: meta))
        }

        if case .array(let summaries)? = profile["summary"] {
            for (offset, value) in summaries.enumerated() {
                guard case .object(let object) = value,
                      let text = object["text"]?.stringValue,
                      !text.isEmpty else {
                    materials.append(mapUnknownEntry(section: "summary", value: value))
                    continue
                }
                materials.append(
                    add(
                        candidateID: object["id"]?.stringValue,
                        prefix: "summary",
                        preferredIndex: offset + 1,
                        type: "summary",
                        title: shortTitle(text),
                        content: text,
                        fields: object.without(["id", "text", "tags"]),
                        tags: unique(object.stringList("tags")),
                        attachments: []
                    )
                )
            }
        } else if let summaries = profile["summary"] {
            materials.append(mapUnknownEntry(section: "summary", value: summaries))
        }

        try mapEducation(profile["education"], into: &materials)
        try mapExperience(profile["experience"], into: &materials)
        try mapProjects(profile["projects"], into: &materials)
        try mapSkills(profile["skills"], into: &materials)
        try mapAwards(profile["awards"], into: &materials)
        try mapOpenSource(profile["open_source"], into: &materials)
        try mapPublications(profile["publications"], into: &materials)
        try mapExtras(profile["extras"], into: &materials)
        try mapAttachments(profile["attachments"], into: &materials)

        for key in profile.keys.sorted() where !Self.knownTopLevelKeys.contains(key) {
            guard let value = profile[key] else { continue }
            if case .array(let entries) = value {
                for entry in entries {
                    materials.append(mapUnknownEntry(section: key, value: entry))
                }
            } else {
                materials.append(mapUnknownEntry(section: key, value: value))
            }
        }

        return materials
    }

    private mutating func mapEducation(
        _ value: JSONValue?,
        into materials: inout [Material]
    ) throws {
        guard let value else { return }
        guard case .array(let entries) = value else {
            materials.append(mapUnknownEntry(section: "education", value: value))
            return
        }

        for (offset, entry) in entries.enumerated() {
            guard case .object(let object) = entry else {
                materials.append(mapUnknownEntry(section: "education", value: entry))
                continue
            }
            let school = object["school"]?.stringValue ?? ""
            let parts = ["degree", "major", "college"].compactMap { object[$0]?.stringValue }
            let title = joinNonEmpty([school] + parts.dropFirst().prefix(1), separator: " · ")
            let (bulletLines, bulletTags) = bullets(from: object["bullets"])

            var blocks: [String] = []
            if let summary = object["summary"]?.stringValue, !summary.isEmpty {
                blocks.append(summary)
            }
            let courses = object.stringList("courses")
            if !courses.isEmpty {
                blocks.append("- 主修课程：" + courses.joined(separator: "、"))
            }
            let awards = object.stringList("awards")
            if !awards.isEmpty {
                blocks.append("- 奖项：" + awards.joined(separator: "；"))
            }
            if !bulletLines.isEmpty {
                blocks.append(bulletLines.joined(separator: "\n"))
            }

            var fields = object.without([
                "id", "school", "courses", "awards", "bullets", "summary", "tags"
            ])
            fields["school"] = .string(school)
            let extractedID = object["id"]?.stringValue
            let id = assignID(candidate: extractedID, prefix: "education", preferredIndex: offset + 1)
            if let extractedID, extractedID != id {
                fields["legacy_id"] = .string(extractedID)
            }
            materials.append(
                make(
                    id: id,
                    type: "education",
                    title: title.isEmpty ? "教育经历" : title,
                    content: blocks.joined(separator: "\n\n"),
                    fields: fields,
                    tags: unique(object.stringList("tags") + bulletTags),
                    attachments: []
                )
            )
        }
    }

    private mutating func mapExperience(
        _ value: JSONValue?,
        into materials: inout [Material]
    ) throws {
        guard let value else { return }
        guard case .array(let entries) = value else {
            materials.append(mapUnknownEntry(section: "experience", value: value))
            return
        }

        for (offset, entry) in entries.enumerated() {
            guard case .object(let object) = entry else {
                materials.append(mapUnknownEntry(section: "experience", value: entry))
                continue
            }
            let org = object["org"]?.stringValue ?? object["company"]?.stringValue ?? ""
            let role = object["role"]?.stringValue ?? ""
            let title = joinNonEmpty([org, role], separator: " · ")
            let (bulletLines, bulletTags) = bullets(from: object["bullets"])
            let content = joinedContent(
                summary: object["summary"]?.stringValue,
                bulletLines: bulletLines
            )

            var fields = object.without(["id", "org", "role", "summary", "bullets", "tags"])
            if !org.isEmpty { fields["org"] = .string(org) }
            if !role.isEmpty { fields["role"] = .string(role) }
            let extractedID = object["id"]?.stringValue
            let id = assignID(candidate: extractedID, prefix: "experience", preferredIndex: offset + 1)
            if let extractedID, extractedID != id {
                fields["legacy_id"] = .string(extractedID)
            }
            materials.append(
                make(
                    id: id,
                    type: "experience",
                    title: title.isEmpty ? "经历" : title,
                    content: content,
                    fields: fields,
                    tags: unique(object.stringList("tags") + bulletTags),
                    attachments: []
                )
            )
        }
    }

    private mutating func mapProjects(
        _ value: JSONValue?,
        into materials: inout [Material]
    ) throws {
        guard let value else { return }
        guard case .array(let entries) = value else {
            materials.append(mapUnknownEntry(section: "project", value: value))
            return
        }

        for (offset, entry) in entries.enumerated() {
            guard case .object(let object) = entry else {
                materials.append(mapUnknownEntry(section: "project", value: entry))
                continue
            }
            let name = object["name"]?.stringValue
                ?? object["title"]?.stringValue
                ?? "项目"
            let (bulletLines, bulletTags) = bullets(from: object["bullets"])
            let content = joinedContent(
                summary: object["summary"]?.stringValue,
                bulletLines: bulletLines
            )

            var fields = object.without([
                "id", "name", "title", "summary", "bullets", "tags", "attachment"
            ])
            var attachments: [String] = []
            if let attachment = object["attachment"]?.stringValue,
               let copied = try copyAttachment(named: attachment, preferAttachmentsFolder: true) {
                attachments.append(copied)
            } else if let attachment = object["attachment"] {
                fields["attachment"] = attachment
            }
            let extractedID = object["id"]?.stringValue
            let id = assignID(candidate: extractedID, prefix: "project", preferredIndex: offset + 1)
            if let extractedID, extractedID != id {
                fields["legacy_id"] = .string(extractedID)
            }
            materials.append(
                make(
                    id: id,
                    type: "project",
                    title: name,
                    content: content,
                    fields: fields,
                    tags: unique(object.stringList("tags") + bulletTags),
                    attachments: attachments
                )
            )
        }
    }

    private mutating func mapSkills(
        _ value: JSONValue?,
        into materials: inout [Material]
    ) throws {
        guard let value else { return }
        guard case .array(let entries) = value else {
            materials.append(mapUnknownEntry(section: "skill", value: value))
            return
        }

        for (offset, entry) in entries.enumerated() {
            guard case .object(let object) = entry else {
                materials.append(mapUnknownEntry(section: "skill", value: entry))
                continue
            }
            let category = object["category"]?.stringValue ?? "技能"
            let items = object.stringList("items")
            materials.append(
                add(
                    candidateID: object["id"]?.stringValue,
                    prefix: "skill",
                    preferredIndex: offset + 1,
                    type: "skill",
                    title: category,
                    content: items.joined(separator: "、"),
                    fields: object.without(["id", "items", "tags"]),
                    tags: unique(object.stringList("tags")),
                    attachments: []
                )
            )
        }
    }

    private mutating func mapAwards(
        _ value: JSONValue?,
        into materials: inout [Material]
    ) throws {
        guard let value else { return }
        guard case .array(let entries) = value else {
            materials.append(mapUnknownEntry(section: "award", value: value))
            return
        }
        for (offset, entry) in entries.enumerated() {
            switch entry {
            case .string(let text):
                materials.append(
                    add(
                        candidateID: nil,
                        prefix: "award",
                        preferredIndex: offset + 1,
                        type: "award",
                        title: shortTitle(text),
                        content: text,
                        fields: [:],
                        tags: ["award"],
                        attachments: []
                    )
                )
            case .object(let object):
                let text = object["title"]?.stringValue
                    ?? object["name"]?.stringValue
                    ?? object["text"]?.stringValue
                    ?? "奖项"
                materials.append(
                    add(
                        candidateID: object["id"]?.stringValue,
                        prefix: "award",
                        preferredIndex: offset + 1,
                        type: "award",
                        title: text,
                        content: object["detail"]?.stringValue ?? "",
                        fields: object.without(["id", "title", "name", "text", "detail", "tags"]),
                        tags: unique(["award"] + object.stringList("tags")),
                        attachments: []
                    )
                )
            default:
                materials.append(mapUnknownEntry(section: "award", value: entry))
            }
        }
    }

    private mutating func mapOpenSource(
        _ value: JSONValue?,
        into materials: inout [Material]
    ) throws {
        guard let value else { return }
        guard case .array(let entries) = value else {
            materials.append(mapUnknownEntry(section: "open_source", value: value))
            return
        }
        for (offset, entry) in entries.enumerated() {
            guard case .object(let object) = entry else {
                materials.append(mapUnknownEntry(section: "open_source", value: entry))
                continue
            }
            let name = object["name"]?.stringValue ?? object["title"]?.stringValue ?? "开源项目"
            materials.append(
                add(
                    candidateID: object["id"]?.stringValue,
                    prefix: "open-source",
                    preferredIndex: offset + 1,
                    type: "open_source",
                    title: name,
                    content: object["desc"]?.stringValue ?? object["description"]?.stringValue ?? "",
                    fields: object.without(["id", "name", "title", "desc", "description", "tags"]),
                    tags: unique(object.stringList("tags")),
                    attachments: []
                )
            )
        }
    }

    private mutating func mapPublications(
        _ value: JSONValue?,
        into materials: inout [Material]
    ) throws {
        guard let value else { return }
        guard case .array(let entries) = value else {
            materials.append(mapUnknownEntry(section: "publication", value: value))
            return
        }
        for (offset, entry) in entries.enumerated() {
            guard case .object(let object) = entry else {
                materials.append(mapUnknownEntry(section: "publication", value: entry))
                continue
            }
            let title = object["title"]?.stringValue ?? "论文或专利"
            let summary = ["authors", "venue", "year", "status"]
                .compactMap { object[$0]?.stringValue }
                .joined(separator: "；")
            var fields = object.without(["id", "title", "tags", "attachment"])
            var attachments: [String] = []
            if let attachment = object["attachment"]?.stringValue,
               let copied = try copyAttachment(named: attachment, preferAttachmentsFolder: true) {
                attachments.append(copied)
            } else if let attachment = object["attachment"] {
                fields["attachment"] = attachment
            }
            materials.append(
                add(
                    candidateID: object["id"]?.stringValue,
                    prefix: "publication",
                    preferredIndex: offset + 1,
                    type: "publication",
                    title: title,
                    content: summary,
                    fields: fields,
                    tags: unique(["publication"] + object.stringList("tags")),
                    attachments: attachments
                )
            )
        }
    }

    private mutating func mapExtras(
        _ value: JSONValue?,
        into materials: inout [Material]
    ) throws {
        guard let value else { return }
        guard case .array(let entries) = value else {
            materials.append(mapUnknownEntry(section: "extra", value: value))
            return
        }
        for (offset, entry) in entries.enumerated() {
            guard case .object(let object) = entry else {
                materials.append(mapUnknownEntry(section: "extra", value: entry))
                continue
            }
            let type = object["type"]?.stringValue ?? "extra"
            let title = object["title"]?.stringValue
                ?? object["name"]?.stringValue
                ?? "补充素材"
            let (bulletLines, bulletTags) = bullets(from: object["bullets"])
            let content = joinedContent(
                summary: object["detail"]?.stringValue ?? object["desc"]?.stringValue,
                bulletLines: bulletLines
            )
            materials.append(
                add(
                    candidateID: object["id"]?.stringValue,
                    prefix: "extra",
                    preferredIndex: offset + 1,
                    type: type,
                    title: title,
                    content: content,
                    fields: object.without([
                        "id", "type", "title", "name", "detail", "desc", "bullets", "tags"
                    ]),
                    tags: unique(object.stringList("tags") + bulletTags),
                    attachments: []
                )
            )
        }
    }

    private mutating func mapAttachments(
        _ value: JSONValue?,
        into materials: inout [Material]
    ) throws {
        guard let value else { return }
        guard case .array(let entries) = value else {
            materials.append(mapUnknownEntry(section: "attachment", value: value))
            return
        }
        for (offset, entry) in entries.enumerated() {
            guard case .object(let object) = entry,
                  let file = object["file"]?.stringValue else {
                materials.append(mapUnknownEntry(section: "attachment", value: entry))
                continue
            }
            var attachments: [String] = []
            if let copied = try copyAttachment(named: file, preferAttachmentsFolder: true) {
                attachments.append(copied)
            }
            materials.append(
                add(
                    candidateID: object["id"]?.stringValue,
                    prefix: "attachment",
                    preferredIndex: offset + 1,
                    type: "attachment",
                    title: file,
                    content: object["desc"]?.stringValue ?? "",
                    fields: object.without(["id", "file", "desc", "tags"]),
                    tags: unique(object.stringList("tags")),
                    attachments: attachments
                )
            )
        }
    }

    private mutating func mapUnknownEntry(section: String, value: JSONValue) -> Material {
        switch value {
        case .object(let object):
            let type = object["type"]?.stringValue ?? section
            let title = object["title"]?.stringValue
                ?? object["name"]?.stringValue
                ?? object["text"]?.stringValue.map(shortTitle)
                ?? shortTitle(section)
            let (bulletLines, bulletTags) = bullets(from: object["bullets"])
            let summary = object["summary"]?.stringValue
                ?? object["detail"]?.stringValue
                ?? object["desc"]?.stringValue
                ?? object["text"]?.stringValue
            return add(
                candidateID: object["id"]?.stringValue,
                prefix: sanitizePrefix(section),
                type: type,
                title: title,
                content: joinedContent(summary: summary, bulletLines: bulletLines),
                fields: object.without([
                    "id", "type", "title", "name", "summary", "detail", "desc", "text",
                    "bullets", "tags"
                ]),
                tags: unique(object.stringList("tags") + bulletTags),
                attachments: []
            )
        case .string(let text):
            return add(
                candidateID: nil,
                prefix: sanitizePrefix(section),
                type: section,
                title: shortTitle(text),
                content: text,
                fields: [:],
                tags: [],
                attachments: []
            )
        default:
            return add(
                candidateID: nil,
                prefix: sanitizePrefix(section),
                type: section,
                title: shortTitle(section),
                content: value.displayText,
                fields: ["legacy_value": value],
                tags: [],
                attachments: []
            )
        }
    }

    private mutating func add(
        candidateID: String?,
        prefix: String,
        preferredIndex: Int? = nil,
        type: String,
        title: String,
        content: String,
        fields: [String: JSONValue],
        tags: [String],
        attachments: [String]
    ) -> Material {
        let id = assignID(candidate: candidateID, prefix: prefix, preferredIndex: preferredIndex)
        return make(
            id: id,
            type: type,
            title: title,
            content: content,
            fields: fields,
            tags: tags,
            attachments: attachments
        )
    }

    private mutating func make(
        id: String,
        type: String,
        title: String,
        content: String,
        fields: [String: JSONValue],
        tags: [String],
        attachments: [String]
    ) -> Material {
        let resolvedType = type.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? "other"
            : type
        let resolvedTitle = title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? "未命名素材"
            : title
        typeCounts[resolvedType, default: 0] += 1
        let now = Date()
        return Material(
            id: id,
            type: resolvedType,
            title: resolvedTitle,
            content: content,
            fields: fields,
            tags: unique(tags),
            attachments: attachments,
            createdAt: now,
            updatedAt: now
        )
    }

    private mutating func assignID(
        candidate: String?,
        prefix: String,
        preferredIndex: Int? = nil
    ) -> String {
        let fallbackPrefix = sanitizePrefix(prefix)
        let trimmed = candidate?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        var base: String
        if TemplateRepository.isValidID(trimmed) {
            base = trimmed
        } else {
            let next = preferredIndex ?? ((counters[fallbackPrefix] ?? 0) + 1)
            counters[fallbackPrefix] = max(counters[fallbackPrefix] ?? 0, next)
            base = "\(fallbackPrefix)-\(next)"
        }

        var resolved = base
        var suffix = 2
        while usedIDs.contains(resolved) {
            resolved = "\(base)-\(suffix)"
            suffix += 1
        }
        usedIDs.insert(resolved)
        return resolved
    }

    private mutating func copyAttachment(
        named rawName: String,
        preferAttachmentsFolder: Bool
    ) throws -> String? {
        let name = rawName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return nil }

        let expanded = (name as NSString).expandingTildeInPath
        let attachmentsFolder = sourceDirectory.appendingPathComponent("attachments", isDirectory: true)
        var candidates: [URL] = []
        if expanded.hasPrefix("/") {
            candidates.append(URL(fileURLWithPath: expanded))
        } else {
            let rootCandidate = sourceDirectory.appendingPathComponent(expanded)
            let nestedCandidate = attachmentsFolder.appendingPathComponent(expanded)
            if preferAttachmentsFolder {
                candidates = [nestedCandidate, rootCandidate]
            } else {
                candidates = [rootCandidate, nestedCandidate]
            }
        }

        guard let source = candidates.first(where: { url in
            var isDirectory: ObjCBool = false
            return FileManager.default.fileExists(atPath: url.path, isDirectory: &isDirectory)
                && !isDirectory.boolValue
        })?.standardizedFileURL else {
            return nil
        }

        if let cached = attachmentCache[source.path] {
            return cached
        }

        let sourceData = try Data(contentsOf: source)
        let originalName = source.lastPathComponent
        var destination = paths.attachmentsDir.appendingPathComponent(originalName)
        if FileManager.default.fileExists(atPath: destination.path) {
            if let existing = try? Data(contentsOf: destination), existing == sourceData {
                let reference = "attachments/\(destination.lastPathComponent)"
                attachmentCache[source.path] = reference
                return reference
            }
            let prefix = String(
                UUID().uuidString.replacingOccurrences(of: "-", with: "").prefix(8)
            ).lowercased()
            destination = paths.attachmentsDir.appendingPathComponent("\(prefix)-\(originalName)")
        }

        try FileManager.default.copyItem(at: source, to: destination)
        attachmentsCopied += 1
        let reference = "attachments/\(destination.lastPathComponent)"
        attachmentCache[source.path] = reference
        return reference
    }

    private func bullets(from value: JSONValue?) -> (lines: [String], tags: [String]) {
        guard case .array(let entries)? = value else { return ([], []) }
        var lines: [String] = []
        var tags: [String] = []
        for entry in entries {
            switch entry {
            case .string(let text):
                let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
                if !trimmed.isEmpty {
                    lines.append("- " + trimmed.replacingOccurrences(of: "\n", with: " "))
                }
            case .object(let object):
                let text = object["text"]?.stringValue
                    ?? object["content"]?.stringValue
                    ?? ""
                let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
                if !trimmed.isEmpty {
                    lines.append("- " + trimmed.replacingOccurrences(of: "\n", with: " "))
                }
                tags.append(contentsOf: object.stringList("tags"))
            default:
                continue
            }
        }
        return (lines, tags)
    }

    private func joinedContent(summary: String?, bulletLines: [String]) -> String {
        var blocks: [String] = []
        if let summary, !summary.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            blocks.append(summary)
        }
        if !bulletLines.isEmpty {
            blocks.append(bulletLines.joined(separator: "\n"))
        }
        return blocks.joined(separator: "\n\n")
    }

    private func shortTitle(_ text: String) -> String {
        let singleLine = text
            .split(whereSeparator: \.isNewline)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .first(where: { !$0.isEmpty }) ?? "未命名素材"
        return String(singleLine.prefix(48))
    }

    private func joinNonEmpty(_ parts: [String], separator: String) -> String {
        parts.filter { !$0.isEmpty }.joined(separator: separator)
    }

    private func sanitizePrefix(_ value: String) -> String {
        let lowered = value.lowercased()
        let mapped = lowered.map { character -> Character in
            if character.isLetter || character.isNumber || character == "-" || character == "_" {
                return character
            }
            return "-"
        }
        let result = String(mapped)
            .trimmingCharacters(in: CharacterSet(charactersIn: "-_"))
        if result.range(of: #"^[A-Za-z0-9][A-Za-z0-9._-]*$"#, options: .regularExpression) != nil {
            return result
        }
        return "material"
    }

    private func unique(_ values: [String]) -> [String] {
        var seen = Set<String>()
        var result: [String] = []
        for value in values {
            let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { continue }
            let key = trimmed.lowercased()
            if seen.insert(key).inserted {
                result.append(trimmed)
            }
        }
        return result
    }
}

private extension JSONValue {
    var stringValue: String? {
        switch self {
        case .string(let value):
            return value
        case .number(let value):
            if value.rounded() == value {
                return String(Int64(value))
            }
            return String(value)
        case .bool(let value):
            return value ? "true" : "false"
        default:
            return nil
        }
    }

    var displayText: String {
        switch self {
        case .string(let value):
            return value
        case .number(let value):
            return String(value)
        case .bool(let value):
            return value ? "true" : "false"
        case .null:
            return ""
        case .array, .object:
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            guard let data = try? encoder.encode(self),
                  let text = String(data: data, encoding: .utf8) else {
                return ""
            }
            return text
        }
    }
}

private extension Dictionary where Key == String, Value == JSONValue {
    func without(_ keys: Set<String>) -> [String: JSONValue] {
        filter { !keys.contains($0.key) }
    }

    func stringList(_ key: String) -> [String] {
        guard case .array(let values)? = self[key] else { return [] }
        return values.compactMap(\.stringValue)
    }
}
