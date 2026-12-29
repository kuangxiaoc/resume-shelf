import Foundation

public enum JSONValue: Codable, Equatable, Sendable {
    case string(String)
    case number(Double)
    case bool(Bool)
    case object([String: JSONValue])
    case array([JSONValue])
    case null

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if container.decodeNil() {
            self = .null
        } else if let value = try? container.decode(Bool.self) {
            self = .bool(value)
        } else if let value = try? container.decode(Double.self) {
            self = .number(value)
        } else if let value = try? container.decode(String.self) {
            self = .string(value)
        } else if let value = try? container.decode([JSONValue].self) {
            self = .array(value)
        } else if let value = try? container.decode([String: JSONValue].self) {
            self = .object(value)
        } else {
            throw DecodingError.dataCorruptedError(
                in: container,
                debugDescription: "Unsupported JSON value"
            )
        }
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        switch self {
        case .string(let value):
            try container.encode(value)
        case .number(let value):
            try container.encode(value)
        case .bool(let value):
            try container.encode(value)
        case .object(let value):
            try container.encode(value)
        case .array(let value):
            try container.encode(value)
        case .null:
            try container.encodeNil()
        }
    }

    public static func parseObject(_ text: String) -> [String: JSONValue]? {
        guard let data = text.data(using: .utf8) else { return nil }
        return try? JSONDecoder().decode([String: JSONValue].self, from: data)
    }

    public static func prettyObject(_ object: [String: JSONValue]) -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        guard
            let data = try? encoder.encode(object),
            let text = String(data: data, encoding: .utf8)
        else {
            return "{}"
        }
        return text
    }
}

public struct Material: Codable, Identifiable, Equatable, Sendable {
    public var id: String
    public var type: String
    public var title: String
    public var content: String
    public var fields: [String: JSONValue]
    public var tags: [String]
    public var attachments: [String]
    public var createdAt: Date?
    public var updatedAt: Date?

    public init(
        id: String = "",
        type: String = "other",
        title: String = "",
        content: String = "",
        fields: [String: JSONValue] = [:],
        tags: [String] = [],
        attachments: [String] = [],
        createdAt: Date? = nil,
        updatedAt: Date? = nil
    ) {
        self.id = id
        self.type = type
        self.title = title
        self.content = content
        self.fields = fields
        self.tags = tags
        self.attachments = attachments
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }

    private enum CodingKeys: String, CodingKey {
        case id
        case type
        case title
        case content
        case fields
        case tags
        case attachments
        case createdAt
        case updatedAt
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decodeIfPresent(String.self, forKey: .id) ?? ""
        type = try container.decodeIfPresent(String.self, forKey: .type) ?? "other"
        title = try container.decodeIfPresent(String.self, forKey: .title) ?? ""
        content = try container.decodeIfPresent(String.self, forKey: .content) ?? ""
        fields = try container.decodeIfPresent([String: JSONValue].self, forKey: .fields) ?? [:]
        tags = try container.decodeIfPresent([String].self, forKey: .tags) ?? []
        attachments = try container.decodeIfPresent([String].self, forKey: .attachments) ?? []
        createdAt = try container.decodeIfPresent(Date.self, forKey: .createdAt)
        updatedAt = try container.decodeIfPresent(Date.self, forKey: .updatedAt)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id, forKey: .id)
        try container.encode(type, forKey: .type)
        try container.encode(title, forKey: .title)
        try container.encode(content, forKey: .content)
        try container.encode(fields, forKey: .fields)
        try container.encode(tags, forKey: .tags)
        try container.encode(attachments, forKey: .attachments)
        try container.encodeIfPresent(createdAt, forKey: .createdAt)
        try container.encodeIfPresent(updatedAt, forKey: .updatedAt)
    }
}

public struct MaterialPatch: Codable, Equatable, Sendable {
    public var type: String?
    public var title: String?
    public var content: String?
    public var fields: [String: JSONValue]?
    public var tags: [String]?
    public var attachments: [String]?

    public init(
        type: String? = nil,
        title: String? = nil,
        content: String? = nil,
        fields: [String: JSONValue]? = nil,
        tags: [String]? = nil,
        attachments: [String]? = nil
    ) {
        self.type = type
        self.title = title
        self.content = content
        self.fields = fields
        self.tags = tags
        self.attachments = attachments
    }
}

public struct MaterialFilter: Sendable {
    public var type: String?
    public var tag: String?
    public var query: String?

    public init(type: String? = nil, tag: String? = nil, query: String? = nil) {
        self.type = type
        self.tag = tag
        self.query = query
    }
}

public struct TemplateManifest: Codable, Equatable, Sendable {
    public var name: String
    public var description: String

    public init(name: String, description: String = "") {
        self.name = name
        self.description = description
    }

    private enum CodingKeys: String, CodingKey {
        case name
        case description
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        name = try container.decode(String.self, forKey: .name)
        description = try container.decodeIfPresent(String.self, forKey: .description) ?? ""
    }
}

public struct TemplateInfo: Codable, Identifiable, Equatable, Sendable {
    public var id: String
    public var name: String
    public var description: String
    public var path: String
    public var examplePath: String
    public var isBuiltin: Bool

    public init(
        id: String,
        name: String,
        description: String,
        path: String,
        examplePath: String,
        isBuiltin: Bool
    ) {
        self.id = id
        self.name = name
        self.description = description
        self.path = path
        self.examplePath = examplePath
        self.isBuiltin = isBuiltin
    }
}

public struct TemplateValidationSummary: Codable, Equatable, Sendable {
    public let template: TemplateInfo
    public let pages: Int
    public let width: Double
    public let height: Double

    public init(template: TemplateInfo, pages: Int, width: Double, height: Double) {
        self.template = template
        self.pages = pages
        self.width = width
        self.height = height
    }
}

public struct TemplateValidation: Sendable {
    public let template: TemplateInfo
    public let pages: Int
    public let pdfData: Data
    public let width: Double
    public let height: Double

    public init(
        template: TemplateInfo,
        pages: Int,
        pdfData: Data,
        width: Double,
        height: Double
    ) {
        self.template = template
        self.pages = pages
        self.pdfData = pdfData
        self.width = width
        self.height = height
    }

    public var summary: TemplateValidationSummary {
        TemplateValidationSummary(
            template: template,
            pages: pages,
            width: width,
            height: height
        )
    }
}

public struct ResumeDraft: Codable, Identifiable, Equatable, Sendable {
    public var id: String
    public var title: String
    public var jd: String
    public var templateID: String
    public var texSource: String
    public var pdfPath: String
    public var updatedAt: Date

    public init(
        id: String = "",
        title: String,
        jd: String,
        templateID: String,
        texSource: String,
        pdfPath: String,
        updatedAt: Date
    ) {
        self.id = id
        self.title = title
        self.jd = jd
        self.templateID = templateID
        self.texSource = texSource
        self.pdfPath = pdfPath
        self.updatedAt = updatedAt
    }
}

public struct RenderOutcome: Codable, Sendable {
    public let pdfPath: String?
    public let storedPDFPath: String
    public let pages: Int
    public let width: Double
    public let height: Double
    public let draft: ResumeDraft

    public init(
        pdfPath: String?,
        storedPDFPath: String,
        pages: Int,
        width: Double,
        height: Double,
        draft: ResumeDraft
    ) {
        self.pdfPath = pdfPath
        self.storedPDFPath = storedPDFPath
        self.pages = pages
        self.width = width
        self.height = height
        self.draft = draft
    }
}

public enum ResumeError: Error, LocalizedError {
    case database(String)
    case notFound(String)
    case invalidInput(String)
    case invalidMaterial(String)
    case templateNotFound(String)
    case invalidTemplate(String)
    case compileFailed(String)
    case invalidPDF(String)
    case io(String)

    public var code: String {
        switch self {
        case .database:
            return "database_error"
        case .notFound:
            return "not_found"
        case .invalidInput:
            return "invalid_input"
        case .invalidMaterial:
            return "invalid_material"
        case .templateNotFound:
            return "template_not_found"
        case .invalidTemplate:
            return "invalid_template"
        case .compileFailed:
            return "compile_failed"
        case .invalidPDF:
            return "invalid_pdf"
        case .io:
            return "io_error"
        }
    }

    public var errorDescription: String? {
        switch self {
        case .database(let message):
            return "数据库错误：\(message)"
        case .notFound(let message):
            return message
        case .invalidInput(let message):
            return "输入错误：\(message)"
        case .invalidMaterial(let message):
            return "素材无效：\(message)"
        case .templateNotFound(let id):
            return "找不到模板：\(id)"
        case .invalidTemplate(let message):
            return "模板无效：\(message)"
        case .compileFailed(let message):
            return "LaTeX 编译失败：\(message)"
        case .invalidPDF(let message):
            return "PDF 无效：\(message)"
        case .io(let message):
            return "文件错误：\(message)"
        }
    }
}
