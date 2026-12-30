import Foundation
import Testing
@testable import ResumeCore

@Suite
final class ResumeCoreTests {
    private let root: URL

    init() throws {
        root = FileManager.default.temporaryDirectory
            .appendingPathComponent("ResumeCoreTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    }

    deinit {
        try? FileManager.default.removeItem(at: root)
    }

    @Test
    func materialCRUDAndArbitraryJSON() throws {
        let workspace = try makeWorkspace()
        let input = Material(
            id: "talk-swift",
            type: "talk",
            title: "本地工具分享",
            content: "第一条措辞\n\n- 第二条措辞",
            fields: [
                "published": .bool(true),
                "score": .number(4.5),
                "metadata": .object([
                    "room": .string("A-101"),
                    "seats": .number(80),
                    "topics": .array([.string("agent"), .string("sqlite")]),
                    "note": .null
                ])
            ],
            tags: ["agent", "swift"],
            attachments: ["attachments/example.pdf"]
        )

        let added = try workspace.addMaterial(input)
        #expect(added.id == "talk-swift")
        #expect(added.type == "talk")
        #expect(try workspace.material(id: "talk-swift").fields == input.fields)

        let updated = try workspace.updateMaterial(
            id: "talk-swift",
            patch: MaterialPatch(
                title: "新的分享标题",
                content: "改过的正文",
                fields: ["year": .number(2026)],
                tags: ["agent"]
            )
        )
        #expect(updated.title == "新的分享标题")
        #expect(updated.content == "改过的正文")
        #expect(updated.fields == ["year": .number(2026)])
        #expect(
            abs(try #require(updated.createdAt).timeIntervalSince1970
                - #require(added.createdAt).timeIntervalSince1970) < 0.001
        )
        #expect(try #require(updated.updatedAt) >= #require(added.updatedAt))

        try workspace.deleteMaterial(id: updated.id)
        #expect(try workspace.listMaterials().isEmpty)
        #expect(throws: ResumeError.self) {
            try workspace.material(id: updated.id)
        }
        #expect(throws: ResumeError.self) {
            try workspace.deleteMaterial(id: updated.id)
        }
    }

    @Test
    func generatedIDFilteringAndValidation() throws {
        let workspace = try makeWorkspace()
        let generated = try workspace.addMaterial(
            Material(
                type: "custom note",
                title: "没有显式 ID",
                content: "包含 UniqueSearchToken",
                tags: ["Alpha", "beta"]
            )
        )
        #expect(generated.id.hasPrefix("mat_"))
        #expect(
            try workspace.listMaterials(
                filter: MaterialFilter(type: "CUSTOM NOTE")
            ).map(\.id) == [generated.id]
        )
        #expect(
            try workspace.listMaterials(
                filter: MaterialFilter(tag: "alpha")
            ).map(\.id) == [generated.id]
        )
        #expect(
            try workspace.listMaterials(
                filter: MaterialFilter(query: "uniquesearchtoken")
            ).map(\.id) == [generated.id]
        )

        #expect(throws: ResumeError.self) {
            try workspace.addMaterial(Material(type: "project", title: ""))
        }
        #expect(throws: ResumeError.self) {
            try workspace.addMaterial(Material(id: "space id", type: "project", title: "x"))
        }
        #expect(throws: ResumeError.self) {
            try workspace.addMaterial(Material(id: generated.id, type: "project", title: "x"))
        }
    }

    @Test
    func sampleLibraryUsesSixFactsIncludingCustomType() throws {
        let workspace = try makeWorkspace()
        let inserted = try workspace.installSampleMaterials()
        #expect(inserted.count == 6)
        let materials = try workspace.listMaterials()
        #expect(materials.count == 6)
        #expect(Set(materials.map(\.id)) == Set([
            "edu-zjnu",
            "exp-backend",
            "proj-storyplay",
            "skill-core",
            "award-scholarship",
            "talk-agent"
        ]))
        #expect(materials.first(where: { $0.id == "talk-agent" })?.type == "talk")

        let secondLoad = try workspace.installSampleMaterials()
        #expect(secondLoad.isEmpty)
        #expect(try workspace.listMaterials().count == 6)
    }

    @Test
    func attachmentFilesAreManagedOnlyWhenUnreferencedAndInsideStore() throws {
        let workspace = try makeWorkspace()
        let source = workspace.paths.root.appendingPathComponent("source.txt")
        try Data("attachment".utf8).write(to: source)
        let material = try workspace.addMaterial(
            Material(type: "project", title: "带附件")
        )
        let withAttachment = try workspace.importAttachment(
            materialID: material.id,
            fileURL: source
        )
        let managedReference = try #require(withAttachment.attachments.first)
        let managedURL = try #require(workspace.managedAttachmentURL(for: managedReference))
        #expect(FileManager.default.fileExists(atPath: managedURL.path))

        _ = try workspace.updateMaterial(
            id: material.id,
            patch: MaterialPatch(attachments: [])
        )
        #expect(!FileManager.default.fileExists(atPath: managedURL.path))

        let sharedFile = workspace.paths.attachmentsDir.appendingPathComponent("shared.txt")
        try Data("shared".utf8).write(to: sharedFile)
        let sharedA = try workspace.addMaterial(
            Material(
                id: "shared-a",
                type: "note",
                title: "A",
                attachments: ["attachments/shared.txt"]
            )
        )
        _ = try workspace.addMaterial(
            Material(
                id: "shared-b",
                type: "note",
                title: "B",
                attachments: ["attachments/shared.txt"]
            )
        )
        try workspace.deleteMaterial(id: sharedA.id)
        #expect(FileManager.default.fileExists(atPath: sharedFile.path))
        try workspace.deleteMaterial(id: "shared-b")
        #expect(!FileManager.default.fileExists(atPath: sharedFile.path))

        let outside = workspace.paths.root.appendingPathComponent("outside.txt")
        try Data("keep".utf8).write(to: outside)
        let traversal = try workspace.addMaterial(
            Material(
                id: "traversal",
                type: "note",
                title: "路径边界",
                attachments: ["attachments/../outside.txt"]
            )
        )
        try workspace.deleteMaterial(id: traversal.id)
        #expect(FileManager.default.fileExists(atPath: outside.path))
    }

    @Test
    func defaultTemplateValidatesAsOnePageA4() throws {
        guard requireXeLaTeX() else { return }
        let workspace = try makeWorkspace()
        let templates = try workspace.listTemplates()
        let defaultTemplate = try #require(templates.first(where: { $0.id == "default" }))
        #expect(defaultTemplate.isBuiltin)
        #expect(defaultTemplate.name == "经典单栏")

        let validation = try workspace.validateTemplate(idOrPath: "default")
        #expect(validation.pages == 1)
        #expect(abs(validation.width - 595.28) <= 2.0)
        #expect(abs(validation.height - 841.89) <= 2.0)
        #expect(validation.pdfData.count > 10_000)
        #expect(validation.summary.pages == 1)
    }

    @Test
    func environmentDiagnosticsReportsFactsForAgent() throws {
        guard requireXeLaTeX() else { return }
        let report = ResumeEnvironment.inspect()
        #expect(report.xelatex.available)
        #expect(report.xelatex.path != nil)
        #expect(report.xelatex.version != nil)
        #expect(report.kpsewhich.available)
        #expect(
            report.builtinTemplatePackages.first(where: { $0.name == "ctexart.cls" })?
                .available == true
        )
    }

    @Test
    func bundledTemplatesResolveFromAppHelperAndSymlink() throws {
        let app = root.appendingPathComponent("简历架.app", isDirectory: true)
        let helper = app.appendingPathComponent(
            "Contents/Helpers/resume",
            isDirectory: false
        )
        let templates = app.appendingPathComponent(
            "Contents/Resources/templates",
            isDirectory: true
        )
        try FileManager.default.createDirectory(
            at: helper.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        try FileManager.default.createDirectory(
            at: templates.appendingPathComponent("default"),
            withIntermediateDirectories: true
        )
        try Data("helper".utf8).write(to: helper)

        let link = root.appendingPathComponent("bin/resume", isDirectory: false)
        try FileManager.default.createDirectory(
            at: link.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        try FileManager.default.createSymbolicLink(
            at: link,
            withDestinationURL: helper
        )

        let located = try #require(
            AppPaths.locateBundledTemplates(fromExecutable: link)
        )
        #expect(located.standardizedFileURL == templates.standardizedFileURL)
    }

    @Test
    func commandLineToolInstallerCreatesAndRefreshesOwnedLink() throws {
        func makeApp(_ name: String, helperText: String) throws -> (URL, URL) {
            let app = root.appendingPathComponent("\(name).app", isDirectory: true)
            let helper = app.appendingPathComponent(
                "Contents/Helpers/resume",
                isDirectory: false
            )
            try FileManager.default.createDirectory(
                at: helper.deletingLastPathComponent(),
                withIntermediateDirectories: true
            )
            try Data(helperText.utf8).write(to: helper)
            try FileManager.default.setAttributes(
                [.posixPermissions: 0o755],
                ofItemAtPath: helper.path
            )
            return (app, helper)
        }

        let home = root.appendingPathComponent("home", isDirectory: true)
        let (firstApp, firstHelper) = try makeApp("First", helperText: "first")
        let first = try CommandLineToolInstaller.install(
            appBundleURL: firstApp,
            homeDirectory: home
        )
        #expect(first.changed)
        #expect(
            try FileManager.default.destinationOfSymbolicLink(
                atPath: first.linkURL.path
            ) == firstHelper.path
        )

        let unchanged = try CommandLineToolInstaller.install(
            appBundleURL: firstApp,
            homeDirectory: home
        )
        #expect(!unchanged.changed)

        let (secondApp, secondHelper) = try makeApp("Second", helperText: "second")
        let refreshed = try CommandLineToolInstaller.install(
            appBundleURL: secondApp,
            homeDirectory: home
        )
        #expect(refreshed.changed)
        #expect(
            try FileManager.default.destinationOfSymbolicLink(
                atPath: refreshed.linkURL.path
            ) == secondHelper.path
        )

        let occupiedHome = root.appendingPathComponent("occupied-home", isDirectory: true)
        let occupiedLink = occupiedHome.appendingPathComponent(
            ".local/bin/resume",
            isDirectory: false
        )
        try FileManager.default.createDirectory(
            at: occupiedLink.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        try Data("other tool".utf8).write(to: occupiedLink)
        #expect(throws: ResumeError.self) {
            try CommandLineToolInstaller.install(
                appBundleURL: secondApp,
                homeDirectory: occupiedHome
            )
        }
        #expect(try Data(contentsOf: occupiedLink) == Data("other tool".utf8))
    }

    @Test
    func renderManagesNamedResumesOnTheShelf() throws {
        guard requireXeLaTeX() else { return }
        let workspace = try makeWorkspace()
        let defaultTemplate = try workspace.template(id: "default")
        let source = try String(contentsOfFile: defaultTemplate.examplePath, encoding: .utf8)
        let outputDirectory = workspace.paths.root.appendingPathComponent(
            "test-output",
            isDirectory: true
        )

        let first = try workspace.render(
            templateID: "default",
            texSource: source,
            jd: "Agent 应用工程实习生｜测试公司\n要求：Python、SQLite",
            title: "全栈开发工程师"
        )
        #expect(first.pages == 1)
        #expect(abs(first.width - 595.28) <= 2.0)
        #expect(abs(first.height - 841.89) <= 2.0)
        #expect(first.pdfPath == nil)
        #expect(FileManager.default.fileExists(atPath: first.storedPDFPath))
        #expect(first.draft.id.hasPrefix("resume_"))
        #expect(first.draft.title == "全栈开发工程师")
        #expect(first.draft.templateID == "default")
        #expect(first.draft.jd == "Agent 应用工程实习生｜测试公司\n要求：Python、SQLite")
        #expect(first.draft.texSource == source)
        #expect(try workspace.listDrafts().map(\.id) == [first.draft.id])

        let draftFiles = try FileManager.default.contentsOfDirectory(
            atPath: workspace.paths.draftDirectory(id: first.draft.id).path
        ).sorted()
        #expect(draftFiles == ["jd.txt", "resume.pdf", "resume.tex"])
        #expect(
            try String(
                contentsOf: workspace.paths
                    .draftDirectory(id: first.draft.id)
                    .appendingPathComponent("jd.txt"),
                encoding: .utf8
            ) == first.draft.jd
        )

        let secondOutput = outputDirectory.appendingPathComponent("agent.pdf")
        let second = try workspace.render(
            templateID: "default",
            texSource: source,
            jd: "Agent 开发工程师｜第二家公司",
            title: "Agent 开发工程师",
            outURL: secondOutput
        )
        #expect(second.draft.id != first.draft.id)
        #expect(second.pdfPath == secondOutput.path)
        #expect(FileManager.default.fileExists(atPath: secondOutput.path))
        #expect(try workspace.listDrafts().count == 2)

        let third = try workspace.render(
            templateID: "default",
            texSource: source,
            jd: "全栈开发工程师\n新的 JD",
            title: "全栈开发工程师"
        )
        #expect(third.draft.id == first.draft.id)
        #expect(third.draft.title == "全栈开发工程师")
        #expect(third.draft.jd == "全栈开发工程师\n新的 JD")
        #expect(third.pdfPath == nil)
        #expect(try workspace.listDrafts().count == 2)
        #expect(
            try String(
                contentsOf: workspace.paths
                    .draftDirectory(id: first.draft.id)
                    .appendingPathComponent("jd.txt"),
                encoding: .utf8
            ) == "全栈开发工程师\n新的 JD"
        )

        let renamed = try workspace.render(
            templateID: "default",
            texSource: source,
            title: "Agent 开发工程师（定制版）",
            draftID: second.draft.id
        )
        #expect(renamed.draft.id == second.draft.id)
        #expect(renamed.draft.title == "Agent 开发工程师（定制版）")
        #expect(renamed.draft.jd == second.draft.jd)
        #expect(try workspace.listDrafts().count == 2)

        try workspace.deleteDraft(id: first.draft.id)
        #expect(
            !FileManager.default.fileExists(
                atPath: workspace.paths.draftDirectory(id: first.draft.id).path
            )
        )
        #expect(try workspace.listDrafts().map(\.id) == [renamed.draft.id])
        #expect(throws: ResumeError.self) {
            try workspace.draft(id: first.draft.id)
        }
        #expect(throws: ResumeError.self) {
            try workspace.deleteDraft(id: first.draft.id)
        }
    }

    @Test
    func legacyCurrentDraftJoinsShelfAndSameTitleUpdatesInPlace() throws {
        guard requireXeLaTeX() else { return }
        let workspace = try makeWorkspace()
        let legacyDirectory = workspace.paths.draftDirectory(id: "current")
        try FileManager.default.createDirectory(
            at: legacyDirectory,
            withIntermediateDirectories: true
        )
        let legacyPDF = legacyDirectory.appendingPathComponent("resume.pdf")
        try Data("legacy".utf8).write(to: legacyPDF)

        let database = try ResumeDatabase(url: workspace.paths.databaseURL)
        try database.saveDraft(
            ResumeDraft(
                id: "current",
                title: "旧版全栈简历",
                jd: "旧 JD",
                templateID: "default",
                texSource: "",
                pdfPath: legacyPDF.path,
                updatedAt: Date()
            )
        )

        #expect(try workspace.listDrafts().map(\.id) == ["current"])

        let template = try workspace.template(id: "default")
        let source = try String(contentsOfFile: template.examplePath, encoding: .utf8)
        let rendered = try workspace.render(
            templateID: "default",
            texSource: source,
            title: "旧版全栈简历"
        )

        #expect(rendered.draft.id == "current")
        #expect(rendered.draft.title == "旧版全栈简历")
        #expect(rendered.draft.jd == "旧 JD")
        #expect(try workspace.listDrafts().count == 1)
        #expect(FileManager.default.fileExists(atPath: rendered.storedPDFPath))
        #expect(
            try FileManager.default.contentsOfDirectory(atPath: legacyDirectory.path)
                .sorted() == ["jd.txt", "resume.pdf", "resume.tex"]
        )
    }

    @Test
    func renderStoresOptionalPhotoAndReusesItOnRerender() throws {
        guard requireXeLaTeX() else { return }
        let workspace = try makeWorkspace()
        let template = try workspace.template(id: "default")
        let baseSource = try String(contentsOfFile: template.examplePath, encoding: .utf8)
        let source = baseSource.replacingOccurrences(
            of: "% \\ResumePhoto{photo.jpg}",
            with: "\\ResumePhoto{photo.png}"
        )
        let photoSource = workspace.paths.root.appendingPathComponent("avatar.png")
        let png = try #require(
            Data(
                base64Encoded:
                    "iVBORw0KGgoAAAANSUhEUgAAAAIAAAACCAIAAAD91JpzAAAAEElEQVR4nGMwTpsJRAwQCgAf7gTJ/qZDUgAAAABJRU5ErkJggg=="
            )
        )
        try png.write(to: photoSource)

        let rendered = try workspace.render(
            templateID: "default",
            texSource: source,
            title: "带照片简历",
            photoURL: photoSource
        )
        let draftDirectory = workspace.paths.draftDirectory(id: rendered.draft.id)
        let storedPhoto = draftDirectory.appendingPathComponent("photo.png")
        #expect(FileManager.default.fileExists(atPath: storedPhoto.path))
        #expect(try Data(contentsOf: storedPhoto) == png)
        #expect(
            try FileManager.default.contentsOfDirectory(atPath: draftDirectory.path)
                .sorted() == ["jd.txt", "photo.png", "resume.pdf", "resume.tex"]
        )

        let rerendered = try workspace.render(
            templateID: "default",
            texSource: source,
            title: "带照片简历"
        )
        #expect(rerendered.draft.id == rendered.draft.id)
        #expect(FileManager.default.fileExists(atPath: storedPhoto.path))

        try workspace.deleteDraft(id: rendered.draft.id)
        #expect(!FileManager.default.fileExists(atPath: draftDirectory.path))
    }

    @Test
    func renderRejectsCompileErrorsAndMultiPagePDFWithoutOutput() throws {
        guard requireXeLaTeX() else { return }
        let workspace = try makeWorkspace()
        let outputDirectory = workspace.paths.root.appendingPathComponent(
            "invalid-output",
            isDirectory: true
        )
        let output = outputDirectory.appendingPathComponent("resume.pdf")

        let invalidSource = """
        \\documentclass{resume}
        \\begin{document}
        \\doesnotexist
        \\end{document}
        """
        do {
            _ = try workspace.render(
                templateID: "default",
                texSource: invalidSource,
                outURL: output
            )
            Issue.record("非法 LaTeX 应失败")
        } catch ResumeError.compileFailed {
        } catch {
            Issue.record("应返回 compileFailed，实际为 \(error)")
        }
        #expect(!FileManager.default.fileExists(atPath: output.path))

        let twoPageSource = """
        \\documentclass{resume}
        \\begin{document}
        Page one
        \\newpage
        Page two
        \\end{document}
        """
        do {
            _ = try workspace.render(
                templateID: "default",
                texSource: twoPageSource,
                outURL: output
            )
            Issue.record("两页 PDF 应失败")
        } catch ResumeError.invalidPDF {
        } catch {
            Issue.record("应返回 invalidPDF，实际为 \(error)")
        }
        #expect(!FileManager.default.fileExists(atPath: output.path))
        #expect(try workspace.listDrafts().isEmpty)
    }

    @Test
    func addValidateAndRemoveUserTemplate() throws {
        guard requireXeLaTeX() else { return }
        let workspace = try makeWorkspace()
        let builtin = try workspace.template(id: "default")
        let source = workspace.paths.root.appendingPathComponent(
            "incoming-template",
            isDirectory: true
        )
        try FileManager.default.copyItem(
            at: URL(fileURLWithPath: builtin.path, isDirectory: true),
            to: source
        )
        let manifest = """
        {"name":"用户模板","description":"测试"}
        """
        try manifest.write(
            to: source.appendingPathComponent("template.json"),
            atomically: true,
            encoding: .utf8
        )

        let added = try workspace.addTemplate(from: source)
        #expect(added.id == "incoming-template")
        #expect(!added.isBuiltin)
        #expect(added.path.hasPrefix(workspace.paths.templatesDir.path))
        let validation = try workspace.validateTemplate(idOrPath: added.id)
        #expect(validation.pages == 1)
        #expect(try workspace.listTemplates().contains(where: { $0.id == added.id }))

        try workspace.removeTemplate(id: added.id)
        #expect(try !workspace.listTemplates().contains(where: { $0.id == added.id }))
        #expect(throws: ResumeError.self) {
            try workspace.removeTemplate(id: "default")
        }

        let invalid = workspace.paths.root.appendingPathComponent(
            "invalid-template",
            isDirectory: true
        )
        try FileManager.default.createDirectory(at: invalid, withIntermediateDirectories: true)
        #expect(throws: ResumeError.self) {
            try workspace.addTemplate(from: invalid)
        }
        #expect(
            !FileManager.default.fileExists(
                atPath: workspace.paths.templatesDir
                    .appendingPathComponent("invalid-template")
                    .path
            )
        )
    }

    @Test
    func yamlImportPreservesStructuredFactsAndCopiesAttachments() throws {
        let workspace = try makeWorkspace()
        let profileDirectory = workspace.paths.root.appendingPathComponent(
            "source-profile",
            isDirectory: true
        )
        let attachmentDirectory = profileDirectory.appendingPathComponent(
            "attachments",
            isDirectory: true
        )
        try FileManager.default.createDirectory(
            at: attachmentDirectory,
            withIntermediateDirectories: true
        )
        try Data("photo".utf8).write(to: profileDirectory.appendingPathComponent("photo.txt"))
        try Data("proof".utf8).write(
            to: attachmentDirectory.appendingPathComponent("proof.txt")
        )

        let yaml = """
        meta:
          name: 测试人物
          phone: "13800000000"
          photo: photo.txt
        projects:
          - id: project-demo
            name: 测试项目
            period: "2026.01"
            tags: [agent, swift]
            summary: 项目摘要
            bullets:
              - text: 第一条 bullet
                tags: [one]
              - 第二条 bullet
            extra_nested:
              stages:
                - stage: 一
                - stage: 二
              enabled: true
        attachments:
          - file: proof.txt
            desc: 证明材料
            tags: [proof]
        custom_section:
          - title: 自定义
            value:
              nested: [1, 2]
        """
        let profileURL = profileDirectory.appendingPathComponent("profile.yaml")
        try yaml.write(to: profileURL, atomically: true, encoding: .utf8)

        let summary = try workspace.importProfileYAML(at: profileURL)
        #expect(!summary.replaced)
        #expect(summary.imported == 4)
        #expect(summary.attachmentsCopied == 2)
        #expect(summary.types["profile"] == 1)
        #expect(summary.types["project"] == 1)
        #expect(summary.types["attachment"] == 1)
        #expect(summary.types["custom_section"] == 1)

        let project = try workspace.material(id: "project-demo")
        #expect(project.type == "project")
        #expect(project.title == "测试项目")
        #expect(
            project.content == "项目摘要\n\n- 第一条 bullet\n- 第二条 bullet"
        )
        #expect(Set(project.tags) == Set(["agent", "swift", "one"]))
        guard case .object(let nested)? = project.fields["extra_nested"],
              case .array(let stages)? = nested["stages"],
              case .bool(true)? = nested["enabled"] else {
            Issue.record("嵌套扩展字段没有保留")
            return
        }
        #expect(stages.count == 2)

        let profile = try workspace.material(id: "profile")
        #expect(profile.type == "profile")
        #expect(profile.fields["phone"] == .string("13800000000"))
        #expect(profile.attachments.count == 1)
        #expect(
            FileManager.default.fileExists(
                atPath: workspace.resolveAttachment(profile.attachments[0]).path
            )
        )

        let attachment = try #require(
            try workspace.listMaterials().first(where: { $0.type == "attachment" })
        )
        #expect(attachment.title == "proof.txt")
        #expect(attachment.content == "证明材料")
        #expect(attachment.attachments.count == 1)

        let custom = try #require(
            try workspace.listMaterials().first(where: { $0.type == "custom_section" })
        )
        #expect(custom.title == "自定义")
        guard case .object(let value)? = custom.fields["value"],
              case .array(let numbers)? = value["nested"] else {
            Issue.record("自定义章节内容没有保留")
            return
        }
        #expect(numbers == [.number(1), .number(2)])

        #expect(throws: ResumeError.self) {
            try workspace.importProfileYAML(at: profileURL)
        }
        let replaced = try workspace.importProfileYAML(
            at: profileURL,
            replaceExisting: true
        )
        #expect(replaced.replaced)
        #expect(replaced.imported == 4)
        #expect(try workspace.listMaterials().count == 4)
    }

    private func makeWorkspace() throws -> ResumeWorkspace {
        try ResumeWorkspace(root: root)
    }

    private func requireXeLaTeX() -> Bool {
        guard LaTeXCompiler.xelatexPath() != nil else {
            Issue.record("当前机器没有系统 xelatex")
            return false
        }
        return true
    }
}
