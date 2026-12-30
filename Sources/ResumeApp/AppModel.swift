import AppKit
import Combine
import Foundation
import ResumeCore

enum AppModule: String, CaseIterable, Identifiable {
    case library
    case templates
    case draft

    var id: String { rawValue }

    var title: String {
        switch self {
        case .library:
            return "素材库"
        case .templates:
            return "模板库"
        case .draft:
            return "简历"
        }
    }

    var systemImage: String {
        switch self {
        case .library:
            return "books.vertical"
        case .templates:
            return "doc.richtext"
        case .draft:
            return "book.closed"
        }
    }
}

struct MaterialFieldRow: Identifiable, Equatable {
    let key: String
    let value: String

    var id: String { key }
}

struct MaterialEditorState: Equatable {
    static let primaryFieldKeys = [
        "period", "role", "org", "company", "school", "degree", "major", "college",
        "direction", "category", "issuer", "year", "name", "phone", "email", "city",
        "age", "gender", "github", "availability", "event", "date", "link", "status"
    ]

    var id = ""
    var type = "other"
    var title = ""
    var content = ""
    var tagsText = ""
    var fieldsText = "{}"
    var attachments: [String] = []
    var isNew = true

    static let empty = MaterialEditorState()

    init() {}

    init(material: Material) {
        id = material.id
        type = material.type
        title = material.title
        content = material.content
        tagsText = material.tags.joined(separator: ", ")
        fieldsText = JSONValue.prettyObject(material.fields)
        attachments = material.attachments
        isNew = false
    }

    func material() throws -> Material {
        let fields: [String: JSONValue]
        if fieldsText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            fields = [:]
        } else if let parsed = JSONValue.parseObject(fieldsText) {
            fields = parsed
        } else {
            throw ResumeError.invalidInput("扩展字段必须是合法的 JSON 对象")
        }

        let tags = tagsText
            .components(separatedBy: CharacterSet(charactersIn: ",，\n"))
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }

        return Material(
            id: isNew ? "" : id,
            type: type,
            title: title,
            content: content,
            fields: fields,
            tags: tags,
            attachments: attachments
        )
    }

    var parsedFields: [String: JSONValue] {
        JSONValue.parseObject(fieldsText) ?? [:]
    }

    var primaryFieldRows: [MaterialFieldRow] {
        let fields = parsedFields
        return Self.primaryFieldKeys.compactMap { key in
            guard let value = fields[key],
                  let text = Self.editableText(value) else {
                return nil
            }
            return MaterialFieldRow(key: key, value: text)
        }
    }

    var supplementalFieldKeys: [String] {
        let fields = parsedFields
        let primary = Set(primaryFieldRows.map(\.key))
        return fields.keys
            .filter { !primary.contains($0) }
            .sorted { $0.localizedCaseInsensitiveCompare($1) == .orderedAscending }
    }

    mutating func setPrimaryField(key: String, value: String) {
        guard var fields = JSONValue.parseObject(fieldsText) else { return }
        if value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            fields.removeValue(forKey: key)
        } else {
            switch fields[key] {
            case .number:
                if let number = Double(value) {
                    fields[key] = .number(number)
                } else {
                    fields[key] = .string(value)
                }
            case .bool:
                if value == "true" {
                    fields[key] = .bool(true)
                } else if value == "false" {
                    fields[key] = .bool(false)
                } else {
                    fields[key] = .string(value)
                }
            default:
                fields[key] = .string(value)
            }
        }
        fieldsText = JSONValue.prettyObject(fields)
    }

    private static func editableText(_ value: JSONValue) -> String? {
        switch value {
        case .string(let text):
            return text
        case .number(let number):
            if number.rounded() == number {
                return String(Int64(number))
            }
            return String(number)
        case .bool(let value):
            return value ? "true" : "false"
        default:
            return nil
        }
    }
}

@MainActor
final class AppModel: ObservableObject {
    @Published var module: AppModule = .library

    @Published var materials: [Material] = []
    @Published var selectedMaterialID: String?
    @Published var editor = MaterialEditorState.empty
    @Published var isCreatingMaterial = false
    @Published var isEditingMaterial = false
    @Published var materialSearch = ""
    @Published var materialTypeFilter = ""
    @Published var materialTagFilter = ""

    @Published var templates: [TemplateInfo] = []
    @Published var selectedTemplateID: String?
    @Published var templatePreviewData: Data?
    @Published var templateStatus = ""
    @Published var isLoadingTemplate = false
    @Published var isAddingTemplate = false

    @Published var drafts: [ResumeDraft] = []
    @Published var selectedDraftID: String?
    @Published var draftPDFData: Data?
    @Published var draftStatus = ""

    @Published var alertMessage: String?

    let workspace: ResumeWorkspace?
    private var templateTask: Task<Void, Never>?
    private var savedEditorState: MaterialEditorState?

    init() {
        do {
            workspace = try ResumeWorkspace()
        } catch {
            workspace = nil
            alertMessage = error.localizedDescription
        }

        if workspace != nil {
            reloadMaterials()
            reloadTemplates()
            refreshDrafts()
        }
    }

    var availableTypes: [String] {
        Array(Set(materials.map(\.type))).sorted {
            $0.localizedCaseInsensitiveCompare($1) == .orderedAscending
        }
    }

    var availableTags: [String] {
        Array(Set(materials.flatMap(\.tags))).sorted {
            $0.localizedCaseInsensitiveCompare($1) == .orderedAscending
        }
    }

    var filteredMaterials: [Material] {
        let query = materialSearch.trimmingCharacters(in: .whitespacesAndNewlines)
        return materials.filter { material in
            if !materialTypeFilter.isEmpty, material.type != materialTypeFilter {
                return false
            }
            if !materialTagFilter.isEmpty, !material.tags.contains(materialTagFilter) {
                return false
            }
            guard !query.isEmpty else { return true }
            let text = [
                material.id,
                material.type,
                material.title,
                material.content,
                material.tags.joined(separator: " "),
                JSONValue.prettyObject(material.fields)
            ].joined(separator: "\n")
            return text.localizedCaseInsensitiveContains(query)
        }
    }

    var materialGroups: [(type: String, items: [Material])] {
        Dictionary(grouping: filteredMaterials, by: \.type)
            .map { (type: $0.key, items: $0.value.sorted {
                $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedAscending
            }) }
            .sorted {
                $0.type.localizedCaseInsensitiveCompare($1.type) == .orderedAscending
            }
    }

    var selectedTemplate: TemplateInfo? {
        templates.first { $0.id == selectedTemplateID }
    }

    var selectedDraft: ResumeDraft? {
        drafts.first { $0.id == selectedDraftID }
    }

    var hasUnsavedMaterialChanges: Bool {
        if isCreatingMaterial {
            return editor != .empty
        }
        guard selectedMaterialID != nil else { return false }
        return editor != savedEditorState
    }

    func openModule(_ target: AppModule) {
        module = target
        if target == .draft {
            refreshDrafts()
        }
    }

    func reloadMaterials() {
        guard let workspace else { return }
        do {
            let preserveEditor = hasUnsavedMaterialChanges
            materials = try workspace.listMaterials()
            if preserveEditor {
                return
            }
            if let selectedMaterialID,
               let material = materials.first(where: { $0.id == selectedMaterialID }) {
                editor = MaterialEditorState(material: material)
                savedEditorState = editor
            } else if !isCreatingMaterial {
                selectedMaterialID = nil
                editor = .empty
                savedEditorState = nil
                isEditingMaterial = false
            }
        } catch {
            alertMessage = error.localizedDescription
        }
    }

    func loadSampleMaterials() {
        guard let workspace else { return }
        do {
            _ = try workspace.installSampleMaterials()
            materials = try workspace.listMaterials()
        } catch {
            alertMessage = error.localizedDescription
        }
    }

    func selectMaterial(_ id: String?) {
        guard let id else {
            if !isCreatingMaterial {
                selectedMaterialID = nil
                editor = .empty
                savedEditorState = nil
                isEditingMaterial = false
            }
            return
        }
        guard let material = materials.first(where: { $0.id == id }) else { return }
        isCreatingMaterial = false
        selectedMaterialID = id
        editor = MaterialEditorState(material: material)
        savedEditorState = editor
        isEditingMaterial = false
    }

    func startNewMaterial() {
        isCreatingMaterial = true
        isEditingMaterial = true
        selectedMaterialID = nil
        editor = .empty
        savedEditorState = nil
    }

    func beginEditingMaterial() {
        guard selectedMaterialID != nil else { return }
        isEditingMaterial = true
    }

    func cancelEditingMaterial() {
        if isCreatingMaterial {
            isCreatingMaterial = false
            selectedMaterialID = nil
            editor = .empty
            savedEditorState = nil
        } else if let savedEditorState {
            editor = savedEditorState
        } else if let selectedMaterialID,
                  let material = materials.first(where: { $0.id == selectedMaterialID }) {
            editor = MaterialEditorState(material: material)
            savedEditorState = editor
        }
        isEditingMaterial = false
    }

    @discardableResult
    func saveMaterial() -> Bool {
        guard let workspace else { return false }
        do {
            let input = try editor.material()
            let saved: Material
            if editor.isNew {
                saved = try workspace.addMaterial(input)
            } else {
                saved = try workspace.updateMaterial(
                    id: editor.id,
                    patch: MaterialPatch(
                        type: input.type,
                        title: input.title,
                        content: input.content,
                        fields: input.fields,
                        tags: input.tags,
                        attachments: input.attachments
                    )
                )
            }
            materials = try workspace.listMaterials()
            selectedMaterialID = saved.id
            isCreatingMaterial = false
            isEditingMaterial = false
            editor = MaterialEditorState(material: saved)
            savedEditorState = editor
            return true
        } catch {
            alertMessage = error.localizedDescription
            return false
        }
    }

    func deleteSelectedMaterial() {
        guard let workspace, !editor.isNew else { return }
        do {
            try workspace.deleteMaterial(id: editor.id)
            materials = try workspace.listMaterials()
            selectedMaterialID = nil
            isCreatingMaterial = false
            isEditingMaterial = false
            editor = .empty
            savedEditorState = nil
        } catch {
            alertMessage = error.localizedDescription
        }
    }

    func attachFile(_ url: URL) {
        guard saveMaterial() else { return }
        guard let workspace else { return }
        let scoped = url.startAccessingSecurityScopedResource()
        defer {
            if scoped {
                url.stopAccessingSecurityScopedResource()
            }
        }

        do {
            let updated = try workspace.importAttachment(materialID: editor.id, fileURL: url)
            materials = try workspace.listMaterials()
            selectedMaterialID = updated.id
            editor = MaterialEditorState(material: updated)
            savedEditorState = editor
            isEditingMaterial = true
        } catch {
            alertMessage = error.localizedDescription
        }
    }

    func removeAttachment(at index: Int) {
        guard editor.attachments.indices.contains(index) else { return }
        editor.attachments.remove(at: index)
    }

    func openAttachment(_ reference: String) {
        guard let workspace else { return }
        let url = workspace.resolveAttachment(reference)
        if FileManager.default.fileExists(atPath: url.path) {
            NSWorkspace.shared.open(url)
        } else {
            alertMessage = "附件文件不存在：\(url.path)"
        }
    }

    func revealAttachment(_ reference: String) {
        guard let workspace else { return }
        let url = workspace.resolveAttachment(reference)
        if FileManager.default.fileExists(atPath: url.path) {
            NSWorkspace.shared.activateFileViewerSelecting([url])
        } else {
            alertMessage = "附件文件不存在：\(url.path)"
        }
    }

    func reloadTemplates(selecting preferredID: String? = nil) {
        guard let workspace else { return }
        do {
            templates = try workspace.listTemplates()
            let candidate = preferredID
                ?? selectedTemplateID
                ?? templates.first(where: { $0.id == "default" })?.id
                ?? templates.first?.id
            if let candidate,
               templates.contains(where: { $0.id == candidate }) {
                selectTemplate(candidate)
            } else if let first = templates.first {
                selectTemplate(first.id)
            } else {
                selectedTemplateID = nil
                templatePreviewData = nil
                templateStatus = "还没有可用模板"
                isLoadingTemplate = false
            }
        } catch {
            alertMessage = error.localizedDescription
        }
    }

    func selectTemplate(_ id: String) {
        guard templates.contains(where: { $0.id == id }) else { return }
        templateTask?.cancel()
        selectedTemplateID = id
        templatePreviewData = nil
        templateStatus = "正在验证 example.tex…"
        isLoadingTemplate = true
        validateTemplate(id: id)
    }

    func validateSelectedTemplate() {
        guard let id = selectedTemplateID else { return }
        validateTemplate(id: id)
    }

    func addTemplate(from url: URL) {
        guard let workspace else { return }
        isAddingTemplate = true
        let scoped = url.startAccessingSecurityScopedResource()
        Task {
            defer {
                if scoped {
                    url.stopAccessingSecurityScopedResource()
                }
                isAddingTemplate = false
            }
            do {
                let info = try await Task.detached(priority: .userInitiated) {
                    try workspace.addTemplate(from: url)
                }.value
                reloadTemplates(selecting: info.id)
            } catch {
                alertMessage = error.localizedDescription
            }
        }
    }

    func removeSelectedTemplate() {
        guard let workspace, let template = selectedTemplate, !template.isBuiltin else { return }
        do {
            try workspace.removeTemplate(id: template.id)
            selectedTemplateID = nil
            reloadTemplates(selecting: "default")
        } catch {
            alertMessage = error.localizedDescription
        }
    }

    func refreshDrafts() {
        guard let workspace else { return }
        do {
            drafts = try workspace.listDrafts()
            if let selectedDraftID,
               let draft = drafts.first(where: { $0.id == selectedDraftID }) {
                loadDraftPDF(draft)
            } else {
                selectedDraftID = nil
                draftPDFData = nil
                draftStatus = ""
            }
        } catch {
            drafts = []
            selectedDraftID = nil
            draftPDFData = nil
            draftStatus = error.localizedDescription
            alertMessage = error.localizedDescription
        }
    }

    func openDraft(_ id: String) {
        guard let draft = drafts.first(where: { $0.id == id }) else { return }
        selectedDraftID = id
        loadDraftPDF(draft)
    }

    func closeDraft() {
        selectedDraftID = nil
        draftPDFData = nil
        draftStatus = ""
    }

    func deleteDraft(_ id: String) {
        guard let workspace else { return }
        do {
            try workspace.deleteDraft(id: id)
            if selectedDraftID == id {
                closeDraft()
            }
            refreshDrafts()
        } catch {
            alertMessage = error.localizedDescription
        }
    }

    func revealDraftPDF() {
        guard let draft = selectedDraft else { return }
        let url = URL(fileURLWithPath: draft.pdfPath)
        if FileManager.default.fileExists(atPath: url.path) {
            NSWorkspace.shared.activateFileViewerSelecting([url])
        } else {
            alertMessage = "草稿 PDF 不存在：\(url.path)"
        }
    }

    func exportSelectedDraft() -> URL? {
        guard let draft = selectedDraft else { return nil }
        let source = URL(fileURLWithPath: draft.pdfPath)
        guard FileManager.default.fileExists(atPath: source.path) else {
            alertMessage = "简历 PDF 不存在：\(source.path)"
            return nil
        }

        do {
            let downloads = try FileManager.default.url(
                for: .downloadsDirectory,
                in: .userDomainMask,
                appropriateFor: nil,
                create: true
            )
            let destination = uniqueExportURL(
                for: draft.title,
                in: downloads
            )
            try FileManager.default.copyItem(at: source, to: destination)
            return destination
        } catch {
            alertMessage = error.localizedDescription
            return nil
        }
    }

    func installCommandLineTool() -> String? {
        do {
            let installation = try CommandLineToolInstaller.install(
                appBundleURL: Bundle.main.bundleURL
            )
            let linkPath = (installation.linkURL.path as NSString)
                .abbreviatingWithTildeInPath
            if installation.changed {
                return """
                已安装到 \(linkPath)。
                终端里可以直接运行 resume --help。
                以后如果移动了“简历架.app”，再点一次即可更新链接。
                """
            }
            return "已经安装好了：\(linkPath)。"
        } catch {
            alertMessage = error.localizedDescription
            return nil
        }
    }

    private func uniqueExportURL(for title: String, in directory: URL) -> URL {
        let invalid = CharacterSet(charactersIn: "/:\\?%*|\"<>")
            .union(.controlCharacters)
            .union(.newlines)
        let pieces = title.components(separatedBy: invalid)
        let cleaned = pieces
            .joined(separator: "-")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let stem = cleaned.isEmpty ? "简历" : String(cleaned.prefix(80))

        var candidate = directory.appendingPathComponent("\(stem).pdf")
        var counter = 2
        while FileManager.default.fileExists(atPath: candidate.path) {
            candidate = directory.appendingPathComponent("\(stem) \(counter).pdf")
            counter += 1
        }
        return candidate
    }

    private func loadDraftPDF(_ draft: ResumeDraft) {
        let pdfURL = URL(fileURLWithPath: draft.pdfPath)
        guard FileManager.default.fileExists(atPath: pdfURL.path) else {
            draftPDFData = nil
            draftStatus = "简历 PDF 不存在：\(pdfURL.path)"
            return
        }

        do {
            draftPDFData = try Data(contentsOf: pdfURL)
            draftStatus = ""
        } catch {
            draftPDFData = nil
            draftStatus = error.localizedDescription
        }
    }

    private func validateTemplate(id: String) {
        guard let workspace else { return }
        templateTask = Task {
            do {
                let validation = try await Task.detached(priority: .userInitiated) {
                    try workspace.validateTemplate(idOrPath: id)
                }.value
                guard !Task.isCancelled, selectedTemplateID == id else { return }
                templatePreviewData = validation.pdfData
                templateStatus = String(
                    format: "验证通过：%d 页 · %.2f × %.2f pt",
                    validation.pages,
                    validation.width,
                    validation.height
                )
                isLoadingTemplate = false
            } catch {
                guard !Task.isCancelled, selectedTemplateID == id else { return }
                templatePreviewData = nil
                templateStatus = "验证失败：\(error.localizedDescription)"
                isLoadingTemplate = false
            }
        }
    }

}
