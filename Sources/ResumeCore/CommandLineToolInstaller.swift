import Foundation

public struct CommandLineToolInstallation: Equatable, Sendable {
    public let linkURL: URL
    public let helperURL: URL
    public let changed: Bool

    public init(linkURL: URL, helperURL: URL, changed: Bool) {
        self.linkURL = linkURL
        self.helperURL = helperURL
        self.changed = changed
    }
}

public enum CommandLineToolInstaller {
    public static func install(
        appBundleURL: URL = Bundle.main.bundleURL,
        homeDirectory: URL = FileManager.default.homeDirectoryForCurrentUser
    ) throws -> CommandLineToolInstallation {
        let fileManager = FileManager.default
        let bundleURL = appBundleURL.resolvingSymlinksInPath().standardizedFileURL
        let helperURL = bundleURL
            .appendingPathComponent("Contents/Helpers/resume", isDirectory: false)
            .standardizedFileURL

        guard fileManager.isExecutableFile(atPath: helperURL.path) else {
            throw ResumeError.invalidInput(
                "当前 App 里没有可用的命令行工具。请从打包后的“简历架.app”运行。"
            )
        }

        let linkURL = homeDirectory
            .standardizedFileURL
            .appendingPathComponent(".local/bin/resume", isDirectory: false)
        let linkDirectory = linkURL.deletingLastPathComponent()
        try fileManager.createDirectory(
            at: linkDirectory,
            withIntermediateDirectories: true
        )

        if let existingTarget = try? fileManager.destinationOfSymbolicLink(
            atPath: linkURL.path
        ) {
            let targetURL = URL(
                fileURLWithPath: existingTarget,
                relativeTo: linkDirectory
            ).standardizedFileURL
            if targetURL.path == helperURL.path {
                return CommandLineToolInstallation(
                    linkURL: linkURL,
                    helperURL: helperURL,
                    changed: false
                )
            }
            guard isOwnedHelper(targetURL) else {
                throw ResumeError.invalidInput(
                    "\(linkURL.path) 已存在，且不是指向“简历架”的链接。请先自行处理该文件。"
                )
            }
            try fileManager.removeItem(at: linkURL)
        } else if fileManager.fileExists(atPath: linkURL.path) {
            throw ResumeError.invalidInput(
                "\(linkURL.path) 已存在，且不是指向“简历架”的链接。请先自行处理该文件。"
            )
        }

        try fileManager.createSymbolicLink(
            at: linkURL,
            withDestinationURL: helperURL
        )
        return CommandLineToolInstallation(
            linkURL: linkURL,
            helperURL: helperURL,
            changed: true
        )
    }

    private static func isOwnedHelper(_ url: URL) -> Bool {
        let path = url.standardizedFileURL.path
        return path.hasSuffix("/Contents/Helpers/resume")
            || path.hasSuffix("/dist/bin/resume")
    }
}
