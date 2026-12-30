import Darwin
import Foundation
import ResumeCore

private struct CLIError: Error, LocalizedError {
    let code: String
    let message: String

    var errorDescription: String? { message }
}

private struct ErrorEnvelope: Encodable {
    struct Payload: Encodable {
        let code: String
        let message: String
    }

    let ok = false
    let error: Payload
}

private struct RenderResult: Encodable {
    let templateID: String
    let pdfPath: String?
    let storedPDFPath: String
    let pages: Int
    let width: Double
    let height: Double
    let draftID: String
    let title: String
    let updatedAt: Date
}

private struct TemplateShowResult: Encodable {
    let template: TemplateInfo
    let example: String
}

private struct SampleResult: Encodable {
    let inserted: Int
    let materials: [Material]
}

private struct DraftEnvelope: Encodable {
    let draft: ResumeDraft?

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        if let draft {
            try container.encode(draft, forKey: .draft)
        } else {
            try container.encodeNil(forKey: .draft)
        }
    }

    private enum CodingKeys: String, CodingKey {
        case draft
    }
}

private struct DraftListItem: Encodable {
    let id: String
    let title: String
    let templateID: String
    let pdfPath: String
    let updatedAt: Date
}

private let encoder: JSONEncoder = {
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
    encoder.dateEncodingStrategy = .iso8601
    return encoder
}()

private let decoder: JSONDecoder = {
    let decoder = JSONDecoder()
    decoder.dateDecodingStrategy = .iso8601
    return decoder
}()

private func run() throws {
    var arguments = Array(CommandLine.arguments.dropFirst())
    guard let command = arguments.first else {
        printHelp()
        return
    }
    arguments.removeFirst()

    switch command {
    case "-h", "--help", "help":
        printHelp()
    case "--version", "version":
        printJSON(["name": "xiaocai-resume", "version": "0.1.1"])
    case "material":
        try runMaterial(arguments)
    case "template":
        try runTemplate(arguments)
    case "render":
        try runRender(arguments)
    case "draft":
        try runDraft(arguments)
    case "doctor":
        try runDoctor(arguments)
    case "sample":
        try runSample(arguments)
    case "import-yaml":
        try runImportYAML(arguments)
    default:
        throw CLIError(code: "unknown_command", message: "未知命令：\(command)。运行 resume --help 查看用法。")
    }
}

private func runMaterial(_ initial: [String]) throws {
    var arguments = initial
    guard let action = arguments.first else {
        throw CLIError(code: "missing_command", message: "缺少 material 子命令。")
    }
    arguments.removeFirst()
    let workspace = try ResumeWorkspace()

    switch action {
    case "list":
        let type = try extractOption("--type", from: &arguments)
        let tag = try extractOption("--tag", from: &arguments)
        let query = try extractOption("--query", from: &arguments)
        try requireNoArguments(arguments, command: "material list")
        let materials = try workspace.listMaterials(
            filter: MaterialFilter(type: type, tag: tag, query: query)
        )
        printJSON(materials)

    case "show":
        try requireOneArgument(arguments, command: "material show <id>")
        printJSON(try workspace.material(id: arguments[0]))

    case "add":
        let jsonPath = try extractOption("--json", from: &arguments)
        try requireNoArguments(arguments, command: "material add --json <file>")
        let material: Material = try decodeJSONInput(path: jsonPath)
        printJSON(try workspace.addMaterial(material))

    case "update":
        let jsonPath = try extractOption("--json", from: &arguments)
        try requireOneArgument(arguments, command: "material update <id> --json <file>")
        let patch: MaterialPatch = try decodeJSONInput(path: jsonPath)
        printJSON(try workspace.updateMaterial(id: arguments[0], patch: patch))

    case "delete":
        try requireOneArgument(arguments, command: "material delete <id>")
        try workspace.deleteMaterial(id: arguments[0])
        printJSON(["deleted": arguments[0]])

    case "attach":
        guard arguments.count == 2 else {
            throw CLIError(code: "invalid_arguments", message: "用法：resume material attach <id> <file>")
        }
        let fileURL = absoluteURL(arguments[1])
        printJSON(try workspace.importAttachment(materialID: arguments[0], fileURL: fileURL))

    default:
        throw CLIError(code: "unknown_command", message: "未知 material 子命令：\(action)")
    }
}

private func runTemplate(_ initial: [String]) throws {
    var arguments = initial
    guard let action = arguments.first else {
        throw CLIError(code: "missing_command", message: "缺少 template 子命令。")
    }
    arguments.removeFirst()
    let workspace = try ResumeWorkspace()

    switch action {
    case "list":
        try requireNoArguments(arguments, command: "template list")
        printJSON(try workspace.listTemplates())

    case "show":
        try requireOneArgument(arguments, command: "template show <id>")
        let info = try workspace.template(id: arguments[0])
        let example = try String(contentsOfFile: info.examplePath, encoding: .utf8)
        printJSON(TemplateShowResult(template: info, example: example))

    case "validate":
        let previewPath = try extractOption("--preview", from: &arguments)
        try requireOneArgument(arguments, command: "template validate <id|path> [--preview <pdf>]")
        let validation = try workspace.validateTemplate(idOrPath: arguments[0])
        if let previewPath {
            let previewURL = absoluteURL(previewPath)
            try FileManager.default.createDirectory(
                at: previewURL.deletingLastPathComponent(),
                withIntermediateDirectories: true
            )
            try validation.pdfData.write(to: previewURL, options: .atomic)
        }
        printJSON(validation.summary)

    case "add":
        try requireOneArgument(arguments, command: "template add <folder>")
        printJSON(try workspace.addTemplate(from: absoluteURL(arguments[0])))

    case "remove":
        try requireOneArgument(arguments, command: "template remove <id>")
        try workspace.removeTemplate(id: arguments[0])
        printJSON(["removed": arguments[0]])

    default:
        throw CLIError(code: "unknown_command", message: "未知 template 子命令：\(action)")
    }
}

private func runRender(_ initial: [String]) throws {
    var arguments = initial
    let templateID = try extractOption("--template", from: &arguments)
    let texPath = try extractOption("--tex", from: &arguments)
    let jdPath = try extractOption("--jd", from: &arguments)
    let outPath = try extractOption("--out", from: &arguments)
    let title = try extractOption("--title", from: &arguments)
    let draftID = try extractOption("--draft", from: &arguments)
    let photoPath = try extractOption("--photo", from: &arguments)
    try requireNoArguments(arguments, command: "render")

    guard let templateID, let texPath else {
        throw CLIError(
            code: "invalid_arguments",
            message: "用法：resume render --template <id> --tex <file> [--jd <file>] [--title <text>] [--draft <id>] [--out <pdf>] [--photo <file>]"
        )
    }

    let workspace = try ResumeWorkspace()
    let texSource = try String(contentsOf: absoluteURL(texPath), encoding: .utf8)
    let jd = try jdPath.map {
        try String(contentsOf: absoluteURL($0), encoding: .utf8)
    }
    let photoURL = photoPath.map { reference in
        reference.hasPrefix("attachments/")
            ? workspace.resolveAttachment(reference)
            : absoluteURL(reference)
    }
    let outcome = try workspace.render(
        templateID: templateID,
        texSource: texSource,
        jd: jd,
        title: title,
        draftID: draftID,
        outURL: outPath.map(absoluteURL),
        photoURL: photoURL
    )
    printJSON(
        RenderResult(
            templateID: templateID,
            pdfPath: outcome.pdfPath,
            storedPDFPath: outcome.storedPDFPath,
            pages: outcome.pages,
            width: outcome.width,
            height: outcome.height,
            draftID: outcome.draft.id,
            title: outcome.draft.title,
            updatedAt: outcome.draft.updatedAt
        )
    )
}

private func runDraft(_ initial: [String]) throws {
    var arguments = initial
    guard let action = arguments.first else {
        throw CLIError(code: "missing_command", message: "缺少 draft 子命令。")
    }
    arguments.removeFirst()
    let workspace = try ResumeWorkspace()
    switch action {
    case "list":
        try requireNoArguments(arguments, command: "draft list")
        let drafts = try workspace.listDrafts().map {
            DraftListItem(
                id: $0.id,
                title: $0.title,
                templateID: $0.templateID,
                pdfPath: $0.pdfPath,
                updatedAt: $0.updatedAt
            )
        }
        printJSON(drafts)

    case "show":
        guard arguments.count <= 1 else {
            throw CLIError(
                code: "invalid_arguments",
                message: "用法：resume draft show [id]"
            )
        }
        let draft: ResumeDraft?
        if let id = arguments.first {
            draft = try workspace.draft(id: id)
        } else {
            draft = try workspace.listDrafts().first
        }
        printJSON(DraftEnvelope(draft: draft))

    case "delete":
        try requireOneArgument(arguments, command: "draft delete <id>")
        try workspace.deleteDraft(id: arguments[0])
        printJSON(["deleted": arguments[0]])

    default:
        throw CLIError(code: "unknown_command", message: "未知 draft 子命令：\(action)")
    }
}

private func runDoctor(_ arguments: [String]) throws {
    try requireNoArguments(arguments, command: "doctor")
    printJSON(ResumeEnvironment.inspect())
}

private func runSample(_ initial: [String]) throws {
    guard initial == ["load"] else {
        throw CLIError(code: "invalid_arguments", message: "用法：resume sample load")
    }
    let inserted = try ResumeWorkspace().installSampleMaterials()
    printJSON(SampleResult(inserted: inserted.count, materials: inserted))
}

private func runImportYAML(_ initial: [String]) throws {
    var arguments = initial
    let replace = extractFlag("--replace", from: &arguments)
    try requireOneArgument(arguments, command: "import-yaml <profile.yaml> [--replace]")
    let result = try ResumeWorkspace().importProfileYAML(
        at: absoluteURL(arguments[0]),
        replaceExisting: replace
    )
    printJSON(result)
}

private func decodeJSONInput<T: Decodable>(path: String?) throws -> T {
    let data: Data
    if let path {
        data = try Data(contentsOf: absoluteURL(path))
    } else {
        data = FileHandle.standardInput.readDataToEndOfFile()
    }
    do {
        return try decoder.decode(T.self, from: data)
    } catch {
        throw CLIError(
            code: "invalid_json",
            message: "JSON 无法解析：\(error.localizedDescription)"
        )
    }
}

private func extractOption(_ name: String, from arguments: inout [String]) throws -> String? {
    guard let index = arguments.firstIndex(of: name) else { return nil }
    guard index + 1 < arguments.count else {
        throw CLIError(code: "invalid_arguments", message: "\(name) 后缺少参数")
    }
    let value = arguments.remove(at: index + 1)
    arguments.remove(at: index)
    return value
}

private func extractFlag(_ name: String, from arguments: inout [String]) -> Bool {
    guard let index = arguments.firstIndex(of: name) else { return false }
    arguments.remove(at: index)
    return true
}

private func requireNoArguments(_ arguments: [String], command: String) throws {
    guard arguments.isEmpty else {
        throw CLIError(
            code: "invalid_arguments",
            message: "\(command) 不接受参数：\(arguments.joined(separator: " "))"
        )
    }
}

private func requireOneArgument(_ arguments: [String], command: String) throws {
    guard arguments.count == 1 else {
        throw CLIError(code: "invalid_arguments", message: "用法：resume \(command)")
    }
}

private func absoluteURL(_ path: String) -> URL {
    let expanded = (path as NSString).expandingTildeInPath
    if expanded.hasPrefix("/") {
        return URL(fileURLWithPath: expanded).standardizedFileURL
    }
    let currentDirectory = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
    return URL(fileURLWithPath: expanded, relativeTo: currentDirectory).standardizedFileURL
}

private func printJSON<T: Encodable>(_ value: T) {
    do {
        let data = try encoder.encode(value)
        FileHandle.standardOutput.write(data)
        FileHandle.standardOutput.write(Data("\n".utf8))
    } catch {
        fputs("{\"ok\":false,\"error\":{\"code\":\"encoding_error\",\"message\":\"输出编码失败\"}}\n", stderr)
    }
}

private func printError(_ error: Error) {
    let code = (error as? ResumeError)?.code
        ?? (error as? CLIError)?.code
        ?? "unexpected_error"
    let message = error.localizedDescription
    if let data = try? encoder.encode(
        ErrorEnvelope(error: .init(code: code, message: message))
    ) {
        FileHandle.standardError.write(data)
        FileHandle.standardError.write(Data("\n".utf8))
    } else {
        fputs("\(message)\n", stderr)
    }
}

private func printHelp() {
    print(
        """
        简历架 / resume 0.1.1
        本地简历工作台。数据库默认位于 ~/Library/Application Support/XiaocaiResume，
        可用 XIAOCAI_RESUME_HOME 指定其他目录。

        素材（供人和 agent 共用）：
          resume material list [--type <type>] [--tag <tag>] [--query <text>]
          resume material show <id>
          resume material add [--json <file>]
          resume material update <id> [--json <file>]
          resume material delete <id>
          resume material attach <id> <file>

        模板（模板文件夹需包含 template.json、resume.cls、example.tex）：
          resume template list
          resume template show <id>
          resume template validate <id|path> [--preview <pdf>]
          resume template add <folder>
          resume template remove <id>

        简历书架与渲染：
          resume render --template <id> --tex <file> [--jd <file>] [--title <text>] [--draft <id>] [--out <pdf>] [--photo <file|attachments/...>]
          resume draft list
          resume draft show [id]
          resume draft delete <id>

        环境诊断：
          resume doctor

        示例与迁移：
          resume sample load
          resume import-yaml <profile.yaml> [--replace]

        约定：
          - 成功时 stdout 输出 JSON；失败时 stderr 输出 JSON，并以非零状态退出。
          - material add/update 未给 --json 时从 stdin 读取 JSON。
          - render 只读取模板、tex 和 JD，不读取或修改素材库。
          - render 默认把结果保存在 app 内部；不同标题新增一份，同一标题覆盖。
          - --draft 可更新指定 ID；--out 可选，只用于额外导出 PDF。
          - --photo 可选，支持 JPG/PNG；编译时统一命名为 photo.jpg 或 photo.png。
          - 同一份简历重渲染且不传 --photo 时，会复用 app 内已有的照片。
          - render 要求系统 xelatex，结果必须为 1 页 A4。
          - 本工具不调用模型、不联网，也不要求安装 skill。
        """
    )
}

do {
    try run()
} catch {
    printError(error)
    exit(1)
}
