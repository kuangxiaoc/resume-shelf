import Foundation

public struct AppPaths: Sendable {
    public let root: URL
    public let databaseURL: URL
    public let attachmentsDir: URL
    public let templatesDir: URL
    public let draftsDir: URL

    public init(root: URL? = nil) throws {
        let resolvedRoot = root ?? Self.defaultRoot()
        self.root = resolvedRoot
        databaseURL = resolvedRoot.appendingPathComponent("resume.sqlite")
        attachmentsDir = resolvedRoot.appendingPathComponent("attachments", isDirectory: true)
        templatesDir = resolvedRoot.appendingPathComponent("templates", isDirectory: true)
        draftsDir = resolvedRoot.appendingPathComponent("drafts", isDirectory: true)

        let fileManager = FileManager.default
        for directory in [resolvedRoot, draftsDir] {
            try fileManager.createDirectory(at: directory, withIntermediateDirectories: true)
        }
        for directory in [attachmentsDir, templatesDir] {
            try fileManager.createDirectory(at: directory, withIntermediateDirectories: true)
        }
    }

    public static func defaultRoot() -> URL {
        if let override = ProcessInfo.processInfo.environment["XIAOCAI_RESUME_HOME"],
           !override.isEmpty {
            return URL(fileURLWithPath: (override as NSString).expandingTildeInPath, isDirectory: true)
        }

        let base = FileManager.default.urls(
            for: .applicationSupportDirectory,
            in: .userDomainMask
        ).first ?? URL(fileURLWithPath: NSHomeDirectory())
            .appendingPathComponent("Library/Application Support", isDirectory: true)

        return base.appendingPathComponent("XiaocaiResume", isDirectory: true)
    }

    public var builtinTemplatesDir: URL? {
        var candidates: [URL] = []
        if let executableURL = Bundle.main.executableURL,
           let located = Self.locateBundledTemplates(fromExecutable: executableURL) {
            return located
        }
        if let argument = CommandLine.arguments.first,
           let located = Self.locateBundledTemplates(
               fromExecutable: URL(fileURLWithPath: argument)
           ) {
            return located
        }
        if let resourceURL = Bundle.main.resourceURL {
            candidates.append(resourceURL.appendingPathComponent("templates", isDirectory: true))
            candidates.append(
                resourceURL
                    .appendingPathComponent(Self.resourceBundleName, isDirectory: true)
                    .appendingPathComponent("templates", isDirectory: true)
            )
        }
        candidates.append(
            Bundle.main.bundleURL
                .appendingPathComponent(Self.resourceBundleName, isDirectory: true)
                .appendingPathComponent("templates", isDirectory: true)
        )
        candidates.append(
            Bundle.main.bundleURL.appendingPathComponent("templates", isDirectory: true)
        )

        for candidate in candidates where Self.isDirectory(candidate) {
            return candidate
        }
        return Bundle.module.url(forResource: "templates", withExtension: nil)
    }

    static func locateBundledTemplates(fromExecutable executableURL: URL) -> URL? {
        let resolvedExecutable = executableURL
            .resolvingSymlinksInPath()
            .standardizedFileURL
        var directory = resolvedExecutable.deletingLastPathComponent()

        for _ in 0..<6 {
            let candidates = [
                directory.appendingPathComponent("templates", isDirectory: true),
                directory
                    .appendingPathComponent(resourceBundleName, isDirectory: true)
                    .appendingPathComponent("templates", isDirectory: true),
                directory
                    .appendingPathComponent("Resources", isDirectory: true)
                    .appendingPathComponent("templates", isDirectory: true),
                directory
                    .appendingPathComponent("Resources", isDirectory: true)
                    .appendingPathComponent(resourceBundleName, isDirectory: true)
                    .appendingPathComponent("templates", isDirectory: true)
            ]
            if let found = candidates.first(where: Self.isDirectory) {
                return found
            }

            let parent = directory.deletingLastPathComponent()
            if parent.path == directory.path {
                break
            }
            directory = parent
        }
        return nil
    }

    public func resolve(_ path: String) -> URL {
        if path.hasPrefix("/") {
            return URL(fileURLWithPath: path)
        }
        return root.appendingPathComponent(path)
    }

    public func draftDirectory(id: String) -> URL {
        draftsDir.appendingPathComponent(id, isDirectory: true)
    }

    private static func isDirectory(_ url: URL) -> Bool {
        var isDirectory: ObjCBool = false
        return FileManager.default.fileExists(
            atPath: url.path,
            isDirectory: &isDirectory
        ) && isDirectory.boolValue
    }

    private static let resourceBundleName = "xiaocai-resume_ResumeCore.bundle"
}
