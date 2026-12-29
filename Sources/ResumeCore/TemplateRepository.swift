import Foundation

struct ResolvedTemplate {
    let info: TemplateInfo
    let directory: URL
}

struct TemplateRepository {
    let paths: AppPaths

    func list() throws -> [TemplateInfo] {
        var templates: [TemplateInfo] = []
        var seen = Set<String>()

        if let builtinRoot = paths.builtinTemplatesDir {
            for directory in try childDirectories(of: builtinRoot) {
                let id = directory.lastPathComponent
                guard let info = try? inspect(directory: directory, id: id, isBuiltin: true) else {
                    continue
                }
                templates.append(info)
                seen.insert(id)
            }
        }

        for directory in try childDirectories(of: paths.templatesDir) {
            let id = directory.lastPathComponent
            guard !seen.contains(id) else { continue }
            guard let info = try? inspect(directory: directory, id: id, isBuiltin: false) else {
                continue
            }
            templates.append(info)
            seen.insert(id)
        }

        return templates.sorted { lhs, rhs in
            if lhs.id == "default" { return rhs.id != "default" }
            if rhs.id == "default" { return false }
            return lhs.name.localizedCaseInsensitiveCompare(rhs.name) == .orderedAscending
        }
    }

    func resolve(id: String) throws -> ResolvedTemplate {
        if let builtinRoot = paths.builtinTemplatesDir {
            let directory = builtinRoot.appendingPathComponent(id, isDirectory: true)
            if isDirectory(directory) {
                let info = try inspect(directory: directory, id: id, isBuiltin: true)
                return ResolvedTemplate(info: info, directory: directory)
            }
        }

        let directory = paths.templatesDir.appendingPathComponent(id, isDirectory: true)
        if isDirectory(directory) {
            let info = try inspect(directory: directory, id: id, isBuiltin: false)
            return ResolvedTemplate(info: info, directory: directory)
        }

        throw ResumeError.templateNotFound(id)
    }

    func resolveForValidation(idOrPath: String) throws -> ResolvedTemplate {
        if let resolved = try? resolve(id: idOrPath) {
            return resolved
        }

        let expanded = (idOrPath as NSString).expandingTildeInPath
        let currentDirectory = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
        let candidate = URL(fileURLWithPath: expanded, relativeTo: currentDirectory)
            .standardizedFileURL
        if isDirectory(candidate) {
            let id = candidate.lastPathComponent
            let isBuiltin = paths.builtinTemplatesDir?
                .appendingPathComponent(id, isDirectory: true)
                .standardizedFileURL == candidate
            let info = try inspect(directory: candidate, id: id, isBuiltin: isBuiltin)
            return ResolvedTemplate(info: info, directory: candidate)
        }

        throw ResumeError.templateNotFound(idOrPath)
    }

    func validate(_ resolved: ResolvedTemplate) throws -> TemplateValidation {
        let exampleURL = resolved.directory.appendingPathComponent("example.tex")
        let compiled = try LaTeXCompiler.compile(
            templateDirectory: resolved.directory,
            texURL: exampleURL
        )
        return TemplateValidation(
            template: resolved.info,
            pages: compiled.pages,
            pdfData: compiled.data,
            width: compiled.width,
            height: compiled.height
        )
    }

    func add(from source: URL) throws -> TemplateInfo {
        let source = source.standardizedFileURL
        guard isDirectory(source) else {
            throw ResumeError.invalidTemplate("模板路径不是文件夹：\(source.path)")
        }

        let id = source.lastPathComponent
        guard Self.isValidID(id) else {
            throw ResumeError.invalidTemplate(
                "模板文件夹名只能包含字母、数字、点、下划线和连字符：\(id)"
            )
        }
        guard id != "default" else {
            throw ResumeError.invalidTemplate("default 是保留的内置模板 ID")
        }

        let destination = paths.templatesDir.appendingPathComponent(id, isDirectory: true)
        guard !FileManager.default.fileExists(atPath: destination.path) else {
            throw ResumeError.invalidInput("模板已存在：\(id)。请先移除旧模板再添加。")
        }

        let resolved = ResolvedTemplate(
            info: try inspect(directory: source, id: id, isBuiltin: false),
            directory: source
        )
        _ = try validate(resolved)

        let staging = paths.templatesDir.appendingPathComponent(
            ".\(id)-\(UUID().uuidString).tmp",
            isDirectory: true
        )
        defer {
            try? FileManager.default.removeItem(at: staging)
        }
        try FileManager.default.copyItem(at: source, to: staging)
        try FileManager.default.moveItem(at: staging, to: destination)
        return try inspect(directory: destination, id: id, isBuiltin: false)
    }

    func remove(id: String) throws {
        guard id != "default" else {
            throw ResumeError.invalidInput("内置模板 default 不能删除")
        }
        let directory = paths.templatesDir.appendingPathComponent(id, isDirectory: true)
        guard isDirectory(directory) else {
            throw ResumeError.templateNotFound(id)
        }
        try FileManager.default.removeItem(at: directory)
    }

    private func inspect(directory: URL, id: String, isBuiltin: Bool) throws -> TemplateInfo {
        guard isDirectory(directory) else {
            throw ResumeError.invalidTemplate("模板路径不是文件夹：\(directory.path)")
        }

        let manifestURL = directory.appendingPathComponent("template.json")
        guard FileManager.default.fileExists(atPath: manifestURL.path) else {
            throw ResumeError.invalidTemplate("缺少 template.json")
        }
        let manifest: TemplateManifest
        do {
            let data = try Data(contentsOf: manifestURL)
            manifest = try JSONDecoder().decode(TemplateManifest.self, from: data)
        } catch {
            throw ResumeError.invalidTemplate(
                "template.json 无法解析：\(error.localizedDescription)"
            )
        }
        guard !manifest.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw ResumeError.invalidTemplate("template.json 的 name 不能为空")
        }

        let classURL = directory.appendingPathComponent("resume.cls")
        guard FileManager.default.fileExists(atPath: classURL.path) else {
            throw ResumeError.invalidTemplate("缺少 resume.cls")
        }
        let exampleURL = directory.appendingPathComponent("example.tex")
        guard FileManager.default.fileExists(atPath: exampleURL.path) else {
            throw ResumeError.invalidTemplate("缺少 example.tex")
        }

        return TemplateInfo(
            id: id,
            name: manifest.name,
            description: manifest.description,
            path: directory.path,
            examplePath: exampleURL.path,
            isBuiltin: isBuiltin
        )
    }

    private func childDirectories(of root: URL) throws -> [URL] {
        guard isDirectory(root) else { return [] }
        return try FileManager.default.contentsOfDirectory(
            at: root,
            includingPropertiesForKeys: [.isDirectoryKey],
            options: [.skipsHiddenFiles]
        )
        .filter(isDirectory)
        .sorted { $0.lastPathComponent < $1.lastPathComponent }
    }

    private func isDirectory(_ url: URL) -> Bool {
        var isDirectory: ObjCBool = false
        return FileManager.default.fileExists(
            atPath: url.path,
            isDirectory: &isDirectory
        ) && isDirectory.boolValue
    }

    static func isValidID(_ id: String) -> Bool {
        id.range(
            of: #"^[A-Za-z0-9][A-Za-z0-9._-]*$"#,
            options: .regularExpression
        ) != nil
    }
}
