import Foundation
import PDFKit

public struct CompiledPDF {
    public let data: Data
    public let pages: Int
    public let width: Double
    public let height: Double
}

enum LaTeXCompiler {
    static let a4Width = 595.28
    static let a4Height = 841.89

    static func compile(
        templateDirectory: URL,
        texURL: URL,
        additionalFiles: [(source: URL, destinationName: String)] = []
    ) throws -> CompiledPDF {
        let fileManager = FileManager.default
        let workDirectory = fileManager.temporaryDirectory
            .appendingPathComponent("xiaocai-resume-\(UUID().uuidString)", isDirectory: true)
        try fileManager.createDirectory(at: workDirectory, withIntermediateDirectories: true)
        defer {
            try? fileManager.removeItem(at: workDirectory)
        }

        try copyContents(of: templateDirectory, to: workDirectory)
        let workTeX = workDirectory.appendingPathComponent("resume.tex")
        if fileManager.fileExists(atPath: workTeX.path) {
            try fileManager.removeItem(at: workTeX)
        }
        try fileManager.copyItem(at: texURL, to: workTeX)
        for file in additionalFiles {
            let destination = workDirectory.appendingPathComponent(file.destinationName)
            if fileManager.fileExists(atPath: destination.path) {
                try fileManager.removeItem(at: destination)
            }
            try fileManager.copyItem(at: file.source, to: destination)
        }

        guard let xelatex = xelatexPath() else {
            throw ResumeError.compileFailed(
                "未找到 xelatex。请安装 MacTeX/BasicTeX，或将 XELATEX 设置为可执行文件路径。"
            )
        }

        let result = try runXeLaTeX(xelatex: xelatex, directory: workDirectory)
        if result.status != 0 {
            let logURL = workDirectory.appendingPathComponent("resume.log")
            let log = (try? String(contentsOf: logURL, encoding: .utf8)) ?? ""
            let details = log.isEmpty ? result.output : log
            throw ResumeError.compileFailed(tail(details, maxCharacters: 4000))
        }

        let logURL = workDirectory.appendingPathComponent("resume.log")
        if let log = try? String(contentsOf: logURL, encoding: .utf8) {
            let fontProblems = log
                .components(separatedBy: .newlines)
                .filter {
                    $0.contains("LaTeX Font Warning:") ||
                        $0.contains("Missing character:")
                }
            if !fontProblems.isEmpty {
                throw ResumeError.compileFailed(
                    "存在缺失字体或字符：\n" +
                        tail(fontProblems.joined(separator: "\n"), maxCharacters: 2000)
                )
            }
        }

        let pdfURL = workDirectory.appendingPathComponent("resume.pdf")
        guard fileManager.fileExists(atPath: pdfURL.path) else {
            throw ResumeError.invalidPDF("xelatex 没有生成 resume.pdf")
        }
        let data = try Data(contentsOf: pdfURL)
        guard let document = PDFDocument(data: data), document.pageCount > 0 else {
            throw ResumeError.invalidPDF("无法读取生成的 PDF")
        }

        let pages = document.pageCount
        guard pages == 1 else {
            throw ResumeError.invalidPDF("PDF 共 \(pages) 页，必须为 1 页")
        }
        guard let page = document.page(at: 0) else {
            throw ResumeError.invalidPDF("PDF 没有第一页")
        }
        let bounds = page.bounds(for: .mediaBox)
        let width = Double(bounds.width)
        let height = Double(bounds.height)
        guard abs(width - a4Width) <= 2.0, abs(height - a4Height) <= 2.0 else {
            throw ResumeError.invalidPDF(
                String(format: "PDF 页面尺寸为 %.1f × %.1f pt，不是 A4", width, height)
            )
        }

        return CompiledPDF(data: data, pages: pages, width: width, height: height)
    }

    private static func copyContents(of source: URL, to destination: URL) throws {
        let fileManager = FileManager.default
        let entries = try fileManager.contentsOfDirectory(
            at: source,
            includingPropertiesForKeys: nil,
            options: []
        )
        for entry in entries {
            let target = destination.appendingPathComponent(entry.lastPathComponent)
            if fileManager.fileExists(atPath: target.path) {
                try fileManager.removeItem(at: target)
            }
            try fileManager.copyItem(at: entry, to: target)
        }
    }

    private static func runXeLaTeX(
        xelatex: String,
        directory: URL
    ) throws -> (status: Int32, output: String) {
        var lastStatus: Int32 = 0
        var lastOutput = ""

        for _ in 0..<2 {
            let process = Process()
            process.executableURL = URL(fileURLWithPath: xelatex)
            process.arguments = [
                "-no-shell-escape",
                "-interaction=nonstopmode",
                "-halt-on-error",
                "-file-line-error",
                "resume.tex"
            ]
            process.currentDirectoryURL = directory
            var environment = ProcessInfo.processInfo.environment
            let texbin = URL(fileURLWithPath: xelatex).deletingLastPathComponent().path
            let existingPath = environment["PATH"] ?? "/usr/bin:/bin:/usr/sbin:/sbin"
            environment["PATH"] = "\(texbin):\(existingPath)"
            process.environment = environment

            let pipe = Pipe()
            process.standardOutput = pipe
            process.standardError = pipe
            try process.run()
            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            process.waitUntilExit()
            lastStatus = process.terminationStatus
            lastOutput = String(data: data, encoding: .utf8) ?? ""
            if lastStatus != 0 {
                break
            }
        }

        return (lastStatus, lastOutput)
    }

    static func xelatexPath() -> String? {
        let fileManager = FileManager.default
        if let explicit = ProcessInfo.processInfo.environment["XELATEX"],
           !explicit.isEmpty,
           fileManager.isExecutableFile(atPath: explicit) {
            return explicit
        }

        let candidates = [
            "/Library/TeX/texbin/xelatex",
            "/usr/local/bin/xelatex",
            "/opt/homebrew/bin/xelatex",
            "/usr/bin/xelatex"
        ]
        for candidate in candidates where fileManager.isExecutableFile(atPath: candidate) {
            return candidate
        }

        let path = ProcessInfo.processInfo.environment["PATH"] ?? ""
        for directory in path.split(separator: ":") {
            let candidate = URL(fileURLWithPath: String(directory))
                .appendingPathComponent("xelatex")
                .path
            if fileManager.isExecutableFile(atPath: candidate) {
                return candidate
            }
        }
        return nil
    }

    private static func tail(_ text: String, maxCharacters: Int) -> String {
        guard text.count > maxCharacters else { return text }
        return String(text.suffix(maxCharacters))
    }
}
