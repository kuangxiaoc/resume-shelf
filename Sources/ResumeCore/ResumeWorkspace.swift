import Foundation

public struct ResumeWorkspace: Sendable {
    public let paths: AppPaths

    public init(root: URL? = nil) throws {
        paths = try AppPaths(root: root)
        _ = try ResumeDatabase(url: paths.databaseURL)
    }

    public func listMaterials(filter: MaterialFilter = MaterialFilter()) throws -> [Material] {
        let database = try openDatabase()
        let materials = try database.allMaterials()
        return materials.filter { material in
            if let type = filter.type,
               material.type.compare(type, options: .caseInsensitive) != .orderedSame {
                return false
            }
            if let tag = filter.tag,
               !material.tags.contains(where: {
                   $0.compare(tag, options: .caseInsensitive) == .orderedSame
               }) {
                return false
            }
            guard let rawQuery = filter.query else { return true }
            let query = rawQuery.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !query.isEmpty else { return true }

            let searchable = [
                material.id,
                material.type,
                material.title,
                material.content,
                JSONValue.prettyObject(material.fields),
                material.tags.joined(separator: " "),
                material.attachments.joined(separator: " ")
            ].joined(separator: "\n")
            return searchable.localizedCaseInsensitiveContains(query)
        }
    }

    public func material(id: String) throws -> Material {
        let database = try openDatabase()
        guard let material = try database.material(id: id) else {
            throw ResumeError.notFound("找不到素材：\(id)")
        }
        return material
    }

    public func addMaterial(_ input: Material) throws -> Material {
        let database = try openDatabase()
        var material = normalized(input)
        if material.id.isEmpty {
            material.id = try uniqueMaterialID(in: database)
        }
        try validateMaterial(material)
        guard TemplateRepository.isValidID(material.id) else {
            throw ResumeError.invalidMaterial(
                "素材 ID 只能包含字母、数字、点、下划线和连字符：\(material.id)"
            )
        }
        guard try database.material(id: material.id) == nil else {
            throw ResumeError.invalidInput("素材 ID 已存在：\(material.id)")
        }

        let now = Date()
        material.createdAt = now
        material.updatedAt = now
        try database.upsert(material: material)
        return material
    }

    public func updateMaterial(id: String, patch: MaterialPatch) throws -> Material {
        let database = try openDatabase()
        guard var material = try database.material(id: id) else {
            throw ResumeError.notFound("找不到素材：\(id)")
        }
        let previousAttachments = material.attachments

        if let type = patch.type { material.type = type }
        if let title = patch.title { material.title = title }
        if let content = patch.content { material.content = content }
        if let fields = patch.fields { material.fields = fields }
        if let tags = patch.tags { material.tags = tags }
        if let attachments = patch.attachments { material.attachments = attachments }

        material = normalized(material)
        try validateMaterial(material)
        material.updatedAt = Date()
        try database.upsert(material: material)
        cleanupUnreferencedAttachments(previousAttachments, in: database)
        return material
    }

    public func deleteMaterial(id: String) throws {
        let database = try openDatabase()
        guard let material = try database.material(id: id) else {
            throw ResumeError.notFound("找不到素材：\(id)")
        }
        guard try database.deleteMaterial(id: id) else {
            throw ResumeError.notFound("找不到素材：\(id)")
        }
        cleanupUnreferencedAttachments(material.attachments, in: database)
    }

    public func importAttachment(materialID: String, fileURL: URL) throws -> Material {
        let source = fileURL.standardizedFileURL
        var isDirectory: ObjCBool = false
        guard FileManager.default.fileExists(atPath: source.path, isDirectory: &isDirectory),
              !isDirectory.boolValue else {
            throw ResumeError.invalidInput("附件不存在或不是文件：\(source.path)")
        }

        let database = try openDatabase()
        guard var material = try database.material(id: materialID) else {
            throw ResumeError.notFound("找不到素材：\(materialID)")
        }

        let prefix = String(UUID().uuidString.replacingOccurrences(of: "-", with: "").prefix(10))
        let filename = "\(prefix)-\(source.lastPathComponent)"
        let destination = paths.attachmentsDir.appendingPathComponent(filename)
        try FileManager.default.copyItem(at: source, to: destination)

        let reference = "attachments/\(filename)"
        material.attachments.append(reference)
        material.updatedAt = Date()
        do {
            try database.upsert(material: material)
        } catch {
            try? FileManager.default.removeItem(at: destination)
            throw error
        }
        return material
    }

    public func listTemplates() throws -> [TemplateInfo] {
        try TemplateRepository(paths: paths).list()
    }

    public func template(id: String) throws -> TemplateInfo {
        try TemplateRepository(paths: paths).resolve(id: id).info
    }

    public func validateTemplate(idOrPath: String) throws -> TemplateValidation {
        let repository = TemplateRepository(paths: paths)
        let resolved = try repository.resolveForValidation(idOrPath: idOrPath)
        return try repository.validate(resolved)
    }

    public func addTemplate(from folderURL: URL) throws -> TemplateInfo {
        try TemplateRepository(paths: paths).add(from: folderURL)
    }

    public func removeTemplate(id: String) throws {
        try TemplateRepository(paths: paths).remove(id: id)
    }

    public func listDrafts() throws -> [ResumeDraft] {
        try openDatabase().allDrafts()
    }

    public func draft(id: String) throws -> ResumeDraft {
        guard let draft = try openDatabase().draft(id: id) else {
            throw ResumeError.notFound("找不到简历：\(id)")
        }
        return draft
    }

    public func deleteDraft(id: String) throws {
        guard TemplateRepository.isValidID(id) else {
            throw ResumeError.invalidInput("简历 ID 不合法：\(id)")
        }
        let database = try openDatabase()
        guard let draft = try database.draft(id: id) else {
            throw ResumeError.notFound("找不到简历：\(id)")
        }
        guard try database.deleteDraft(id: id) else {
            throw ResumeError.notFound("找不到简历：\(id)")
        }

        let directory = paths.draftDirectory(id: draft.id)
        if FileManager.default.fileExists(atPath: directory.path) {
            try FileManager.default.removeItem(at: directory)
        }
    }

    public func render(
        templateID: String,
        texURL: URL,
        jdURL: URL? = nil,
        title: String? = nil,
        draftID: String? = nil,
        outURL: URL? = nil,
        photoURL: URL? = nil
    ) throws -> RenderOutcome {
        let texSource = try String(contentsOf: texURL, encoding: .utf8)
        let jd = try jdURL.map { try String(contentsOf: $0, encoding: .utf8) }
        return try render(
            templateID: templateID,
            texSource: texSource,
            jd: jd,
            title: title,
            draftID: draftID,
            outURL: outURL,
            photoURL: photoURL
        )
    }

    public func render(
        templateID: String,
        texSource: String,
        jd: String? = nil,
        title: String? = nil,
        draftID: String? = nil,
        outURL: URL? = nil,
        photoURL: URL? = nil
    ) throws -> RenderOutcome {
        guard !texSource.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw ResumeError.invalidInput("LaTeX 源文件不能为空")
        }

        let finalOutput = outURL.map(absoluteURL)
        if let finalOutput {
            guard finalOutput.pathExtension.lowercased() == "pdf" else {
                throw ResumeError.invalidInput("输出文件必须使用 .pdf 扩展名")
            }
        }

        let repository = TemplateRepository(paths: paths)
        let resolvedTemplate = try repository.resolve(id: templateID)
        _ = try repository.validate(resolvedTemplate)
        let database = try openDatabase()

        var existingDraft: ResumeDraft?
        if let rawID = draftID?.trimmingCharacters(in: .whitespacesAndNewlines),
           !rawID.isEmpty {
            guard TemplateRepository.isValidID(rawID) else {
                throw ResumeError.invalidInput("简历 ID 不合法：\(rawID)")
            }
            guard let found = try database.draft(id: rawID) else {
                throw ResumeError.notFound("找不到简历：\(rawID)")
            }
            existingDraft = found
        }

        let titleHint = normalizedTitle(title) ?? titleFromJD(jd ?? "")
        if existingDraft == nil, let titleHint {
            existingDraft = try database.allDrafts().first {
                $0.title.localizedCaseInsensitiveCompare(titleHint) == .orderedSame
            }
        }

        let finalJD = jd ?? existingDraft?.jd ?? ""
        let finalTitle = normalizedTitle(title)
            ?? titleFromJD(finalJD)
            ?? existingDraft?.title
            ?? finalOutput?.deletingPathExtension().lastPathComponent
            ?? "未命名简历"
        let resolvedID: String
        if let existingID = existingDraft?.id {
            resolvedID = existingID
        } else {
            resolvedID = try uniqueDraftID(in: database)
        }
        let photo = try photoInput(photoURL: photoURL, existingDraft: existingDraft)

        let temporaryTeX = FileManager.default.temporaryDirectory
            .appendingPathComponent("xiaocai-resume-source-\(UUID().uuidString).tex")
        defer {
            try? FileManager.default.removeItem(at: temporaryTeX)
        }
        try texSource.write(to: temporaryTeX, atomically: true, encoding: .utf8)

        let compiled = try LaTeXCompiler.compile(
            templateDirectory: resolvedTemplate.directory,
            texURL: temporaryTeX,
            additionalFiles: photo.map {
                [(source: $0.sourceURL, destinationName: $0.filename)]
            } ?? []
        )

        let draftDirectory = paths.draftDirectory(id: resolvedID)
        try FileManager.default.createDirectory(
            at: draftDirectory,
            withIntermediateDirectories: true
        )
        let storedPDF = draftDirectory.appendingPathComponent("resume.pdf")
        let storedTeX = draftDirectory.appendingPathComponent("resume.tex")
        let storedJD = draftDirectory.appendingPathComponent("jd.txt")
        if let photo {
            let photoData = try Data(contentsOf: photo.sourceURL)
            try photoData.write(
                to: draftDirectory.appendingPathComponent(photo.filename),
                options: .atomic
            )
            let alternateFilename = photo.filename == "photo.jpg"
                ? "photo.png"
                : "photo.jpg"
            let alternateURL = draftDirectory.appendingPathComponent(alternateFilename)
            if FileManager.default.fileExists(atPath: alternateURL.path) {
                try FileManager.default.removeItem(at: alternateURL)
            }
        }
        try compiled.data.write(to: storedPDF, options: .atomic)

        if let finalOutput {
            try FileManager.default.createDirectory(
                at: finalOutput.deletingLastPathComponent(),
                withIntermediateDirectories: true
            )
            if finalOutput.standardizedFileURL != storedPDF.standardizedFileURL {
                try compiled.data.write(to: finalOutput, options: .atomic)
            }
        }
        try texSource.write(to: storedTeX, atomically: true, encoding: .utf8)
        try finalJD.write(to: storedJD, atomically: true, encoding: .utf8)

        let draft = ResumeDraft(
            id: resolvedID,
            title: finalTitle,
            jd: finalJD,
            templateID: templateID,
            texSource: texSource,
            pdfPath: storedPDF.path,
            updatedAt: Date()
        )
        try database.saveDraft(draft)

        return RenderOutcome(
            pdfPath: finalOutput?.path,
            storedPDFPath: storedPDF.path,
            pages: compiled.pages,
            width: compiled.width,
            height: compiled.height,
            draft: draft
        )
    }

    public func installSampleMaterials() throws -> [Material] {
        let database = try openDatabase()
        let existing = Set(try database.allMaterials().map(\.id))
        var inserted: [Material] = []

        for sample in SyntheticSamples.materials where !existing.contains(sample.id) {
            var material = sample
            let now = Date()
            material.createdAt = now
            material.updatedAt = now
            try database.upsert(material: material)
            inserted.append(material)
        }
        return inserted
    }

    public func resolveAttachment(_ reference: String) -> URL {
        paths.resolve(reference)
    }

    public func managedAttachmentURL(for reference: String) -> URL? {
        guard reference.hasPrefix("attachments/") else { return nil }
        let root = paths.attachmentsDir.standardizedFileURL.path
        let target = paths.resolve(reference).standardizedFileURL
        guard target.path.hasPrefix(root + "/") else { return nil }
        return target
    }

    private func openDatabase() throws -> ResumeDatabase {
        try ResumeDatabase(url: paths.databaseURL)
    }

    private func normalized(_ material: Material) -> Material {
        var result = material
        result.id = material.id.trimmingCharacters(in: .whitespacesAndNewlines)
        result.type = material.type.trimmingCharacters(in: .whitespacesAndNewlines)
        result.title = material.title.trimmingCharacters(in: .whitespacesAndNewlines)
        result.tags = material.tags.filter {
            !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }
        result.attachments = material.attachments.filter {
            !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }
        return result
    }

    private func uniqueMaterialID(in database: ResumeDatabase) throws -> String {
        while true {
            let candidate = "mat_" + UUID().uuidString
                .replacingOccurrences(of: "-", with: "")
                .prefix(12)
                .lowercased()
            if try database.material(id: candidate) == nil {
                return candidate
            }
        }
    }

    private func uniqueDraftID(in database: ResumeDatabase) throws -> String {
        while true {
            let candidate = "resume_" + UUID().uuidString
                .replacingOccurrences(of: "-", with: "")
                .prefix(12)
                .lowercased()
            if try database.draft(id: candidate) == nil {
                return candidate
            }
        }
    }

    private func validateMaterial(_ material: Material) throws {
        guard !material.type.isEmpty else {
            throw ResumeError.invalidMaterial("type 不能为空")
        }
        guard !material.title.isEmpty else {
            throw ResumeError.invalidMaterial("title 不能为空")
        }
    }

    private func cleanupUnreferencedAttachments(
        _ candidates: [String],
        in database: ResumeDatabase
    ) {
        guard let remaining = try? database.allMaterials() else { return }
        let referenced = Set(remaining.flatMap(\.attachments))
        for reference in candidates where !referenced.contains(reference) {
            guard let url = managedAttachmentURL(for: reference),
                  FileManager.default.fileExists(atPath: url.path) else {
                continue
            }
            try? FileManager.default.removeItem(at: url)
        }
    }

    private func absoluteURL(_ url: URL) -> URL {
        if url.path.hasPrefix("/") {
            return url.standardizedFileURL
        }
        let currentDirectory = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
        return URL(fileURLWithPath: url.path, relativeTo: currentDirectory).standardizedFileURL
    }

    private func normalizedTitle(_ title: String?) -> String? {
        guard let value = title?.trimmingCharacters(in: .whitespacesAndNewlines),
              !value.isEmpty else {
            return nil
        }
        return String(value.prefix(80))
    }

    private func titleFromJD(_ jd: String) -> String? {
        guard let line = jd
            .split(whereSeparator: \.isNewline)
            .map({ $0.trimmingCharacters(in: .whitespacesAndNewlines) })
            .first(where: { !$0.isEmpty }) else {
            return nil
        }
        let trimmed = line.trimmingCharacters(in: CharacterSet(charactersIn: "# "))
        guard !trimmed.isEmpty else { return nil }
        return String(trimmed.prefix(80))
    }

    private struct PhotoInput {
        let sourceURL: URL
        let filename: String
    }

    private func photoInput(
        photoURL: URL?,
        existingDraft: ResumeDraft?
    ) throws -> PhotoInput? {
        if let photoURL {
            let source = absoluteURL(photoURL)
            var isDirectory: ObjCBool = false
            guard FileManager.default.fileExists(
                atPath: source.path,
                isDirectory: &isDirectory
            ), !isDirectory.boolValue else {
                throw ResumeError.invalidInput("照片不存在或不是文件：\(source.path)")
            }

            let filename: String
            switch source.pathExtension.lowercased() {
            case "jpg", "jpeg":
                filename = "photo.jpg"
            case "png":
                filename = "photo.png"
            default:
                throw ResumeError.invalidInput("照片只支持 JPG 或 PNG：\(source.path)")
            }
            return PhotoInput(sourceURL: source, filename: filename)
        }

        guard let existingDraft else { return nil }
        let directory = paths.draftDirectory(id: existingDraft.id)
        for filename in ["photo.jpg", "photo.png"] {
            let candidate = directory.appendingPathComponent(filename)
            if FileManager.default.fileExists(atPath: candidate.path) {
                return PhotoInput(sourceURL: candidate, filename: filename)
            }
        }
        return nil
    }
}
