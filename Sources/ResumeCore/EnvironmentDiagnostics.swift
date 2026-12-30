import Foundation

public struct EnvironmentTool: Encodable, Sendable {
    public let available: Bool
    public let path: String?
    public let version: String?
    public let error: String?
}

public struct EnvironmentPackage: Encodable, Sendable {
    public let name: String
    public let available: Bool
    public let path: String?
}

public struct EnvironmentReport: Encodable, Sendable {
    public let xelatex: EnvironmentTool
    public let kpsewhich: EnvironmentTool
    public let builtinTemplatePackages: [EnvironmentPackage]
}

public enum ResumeEnvironment {
    private static let builtinTemplatePackages = [
        "ctexart.cls",
        "xeCJK.sty",
        "xeCJKfntef.sty",
        "zhnumber.sty",
        "geometry.sty",
        "fancyhdr.sty",
        "enumitem.sty",
        "footmisc.sty",
        "hyperref.sty",
        "xcolor.sty",
        "graphicx.sty"
    ]

    public static func inspect() -> EnvironmentReport {
        let xelatexPath = LaTeXCompiler.xelatexPath()
        let xelatex = inspectTool(path: xelatexPath, missingMessage: "未找到 xelatex")
        let kpsewhichPath = findKpsewhich(xelatexPath: xelatexPath)
        let kpsewhich = inspectTool(
            path: kpsewhichPath,
            missingMessage: "未找到 kpsewhich"
        )

        let packages = builtinTemplatePackages.map { name in
            guard kpsewhich.available, let kpsewhichPath else {
                return EnvironmentPackage(name: name, available: false, path: nil)
            }
            let result = runTool(path: kpsewhichPath, arguments: [name])
            let path = result.status == 0
                ? firstLine(result.output)
                : nil
            return EnvironmentPackage(
                name: name,
                available: path != nil,
                path: path
            )
        }

        return EnvironmentReport(
            xelatex: xelatex,
            kpsewhich: kpsewhich,
            builtinTemplatePackages: packages
        )
    }

    private static func inspectTool(
        path: String?,
        missingMessage: String
    ) -> EnvironmentTool {
        guard let path else {
            return EnvironmentTool(
                available: false,
                path: nil,
                version: nil,
                error: missingMessage
            )
        }

        let result = runTool(path: path, arguments: ["--version"])
        let version = firstLine(result.output)
        if result.status == 0 {
            return EnvironmentTool(
                available: true,
                path: path,
                version: version,
                error: nil
            )
        }
        return EnvironmentTool(
            available: false,
            path: path,
            version: nil,
            error: truncate(result.output.isEmpty ? result.error : result.output)
        )
    }

    private static func findKpsewhich(xelatexPath: String?) -> String? {
        if let xelatexPath {
            let sibling = URL(fileURLWithPath: xelatexPath)
                .deletingLastPathComponent()
                .appendingPathComponent("kpsewhich")
                .path
            if FileManager.default.isExecutableFile(atPath: sibling) {
                return sibling
            }
        }

        var directories = [
            "/Library/TeX/texbin",
            "/usr/local/bin",
            "/opt/homebrew/bin",
            "/usr/bin"
        ]
        let path = ProcessInfo.processInfo.environment["PATH"] ?? ""
        directories.append(contentsOf: path.split(separator: ":").map(String.init))

        for directory in directories {
            let candidate = URL(fileURLWithPath: directory)
                .appendingPathComponent("kpsewhich")
                .path
            if FileManager.default.isExecutableFile(atPath: candidate) {
                return candidate
            }
        }
        return nil
    }

    private static func runTool(
        path: String,
        arguments: [String]
    ) -> (status: Int32, output: String, error: String) {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: path)
        process.arguments = arguments

        var environment = ProcessInfo.processInfo.environment
        let toolDirectory = URL(fileURLWithPath: path).deletingLastPathComponent().path
        let existingPath = environment["PATH"] ?? "/usr/bin:/bin:/usr/sbin:/sbin"
        environment["PATH"] = "\(toolDirectory):\(existingPath)"
        process.environment = environment

        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = pipe
        do {
            try process.run()
            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            process.waitUntilExit()
            return (
                process.terminationStatus,
                String(data: data, encoding: .utf8) ?? "",
                ""
            )
        } catch {
            return (-1, "", error.localizedDescription)
        }
    }

    private static func firstLine(_ output: String) -> String? {
        output
            .split(whereSeparator: \.isNewline)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .first { !$0.isEmpty }
    }

    private static func truncate(_ text: String) -> String {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        return String(trimmed.prefix(800))
    }
}
