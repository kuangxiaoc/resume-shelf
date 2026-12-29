import AppKit
import PDFKit
import ResumeCore
import SwiftUI

struct DraftWorkspace: View {
    @EnvironmentObject private var model: AppModel

    var body: some View {
        if let draft = model.selectedDraft {
            ResumeReaderView(draft: draft)
        } else {
            ResumeShelfView()
        }
    }
}

private struct ResumeShelfView: View {
    @EnvironmentObject private var model: AppModel

    private let columns = [
        GridItem(.adaptive(minimum: 160, maximum: 210), spacing: 30, alignment: .top)
    ]

    var body: some View {
        VStack(spacing: 0) {
            PanelHeader(
                title: "简历书架",
                subtitle: "agent 生成的简历都在这里；点封面阅读，界面不直接编辑"
            ) {
                Button {
                    model.refreshDrafts()
                } label: {
                    Label("刷新", systemImage: "arrow.clockwise")
                }
                .buttonStyle(.bordered)
            }

            Divider()

            if model.drafts.isEmpty {
                emptyShelf
            } else {
                ScrollView {
                    LazyVGrid(columns: columns, alignment: .center, spacing: 34) {
                        ForEach(model.drafts) { draft in
                            Button {
                                model.openDraft(draft.id)
                            } label: {
                                ResumeBookCard(draft: draft)
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("打开 \(draft.title)")
                        }
                    }
                    .padding(.horizontal, 34)
                    .padding(.vertical, 32)
                }
                .background(
                    Color(nsColor: .underPageBackgroundColor).opacity(0.42)
                )
            }
        }
    }

    private var emptyShelf: some View {
        VStack(spacing: 14) {
            Image(systemName: "books.vertical")
                .font(.system(size: 38))
                .foregroundStyle(.secondary)
            Text("书架还是空的")
                .font(.title3.weight(.semibold))
            Text("让外部 agent 写好 .tex 后调用 resume render。不同标题会新增一本，同名会覆盖。")
                .font(.callout)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 420)
        }
        .padding(32)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

private struct ResumeBookCard: View {
    let draft: ResumeDraft

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            ResumeCoverView(
                pdfPath: draft.pdfPath,
                updatedAt: draft.updatedAt
            )

            Text(draft.title)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(.primary)
                .multilineTextAlignment(.leading)
                .lineLimit(2)
                .frame(maxWidth: .infinity, alignment: .leading)

            Text(
                draft.updatedAt.formatted(
                    date: .abbreviated,
                    time: .omitted
                )
            )
            .font(.caption2)
            .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .contentShape(Rectangle())
    }
}

private struct ResumeCoverView: View {
    let pdfPath: String
    let updatedAt: Date

    @State private var thumbnail: NSImage?

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(Color.white)

            if let thumbnail {
                Image(nsImage: thumbnail)
                    .resizable()
                    .interpolation(.high)
                    .scaledToFit()
            } else {
                VStack(spacing: 8) {
                    Image(systemName: "doc.richtext")
                        .font(.system(size: 28))
                    Text("PDF")
                        .font(.caption2.weight(.semibold))
                }
                .foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity)
        .aspectRatio(210.0 / 297.0, contentMode: .fit)
        .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .stroke(Color.black.opacity(0.08), lineWidth: 1)
        )
        .shadow(color: .black.opacity(0.18), radius: 8, x: 0, y: 5)
        .task(id: updatedAt) {
            thumbnail = makeThumbnail()
        }
    }

    private func makeThumbnail() -> NSImage? {
        guard let document = PDFDocument(url: URL(fileURLWithPath: pdfPath)),
              let page = document.page(at: 0) else {
            return nil
        }
        return page.thumbnail(
            of: NSSize(width: 420, height: 594),
            for: .mediaBox
        )
    }
}

private struct ResumeReaderView: View {
    @EnvironmentObject private var model: AppModel

    let draft: ResumeDraft

    @State private var detail: ReadOnlyDraftDetail?
    @State private var confirmDelete = false
    @State private var exportedFile: URL?

    var body: some View {
        VStack(spacing: 0) {
            readerHeader
            Divider()
            readerBody
        }
        .sheet(item: $detail) { detail in
            ReadOnlyDraftSheet(detail: detail) {
                self.detail = nil
            }
        }
        .alert("直接删除这份简历？", isPresented: $confirmDelete) {
            Button("删除", role: .destructive) {
                model.deleteDraft(draft.id)
            }
            Button("取消", role: .cancel) {}
        } message: {
            Text("确认后从 SQLite 和 app 数据目录删除，不保留归档、撤销或恢复副本。")
        }
    }

    private var readerHeader: some View {
        HStack(spacing: 12) {
            Button {
                model.closeDraft()
            } label: {
                Label("书架", systemImage: "chevron.left")
            }
            .buttonStyle(.plain)
            .foregroundStyle(Color.accentColor)

            Divider()
                .frame(height: 24)

            VStack(alignment: .leading, spacing: 2) {
                Text(draft.title)
                    .font(.system(size: 17, weight: .semibold))
                    .lineLimit(1)
                Text(
                    "模板：\(templateName) · 更新于 \(draft.updatedAt.formatted(date: .abbreviated, time: .shortened))"
                )
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(1)
            }

            Spacer()

            Button {
                exportedFile = model.exportSelectedDraft()
            } label: {
                Label("导出", systemImage: "square.and.arrow.up")
            }
            .buttonStyle(.bordered)
            .help("导出到默认下载目录")
            .alert("已导出到下载", isPresented: exportAlertPresented) {
                Button("好", role: .cancel) {}
            } message: {
                Text(exportedFile?.lastPathComponent ?? "")
            }

            Menu {
                Button("查看 JD") {
                    detail = ReadOnlyDraftDetail(
                        title: "JD",
                        text: draft.jd.isEmpty ? "这份简历没有保存 JD。" : draft.jd,
                        monospaced: false
                    )
                }

                Button("查看 LaTeX 源码") {
                    detail = ReadOnlyDraftDetail(
                        title: "LaTeX 源码（只读）",
                        text: draft.texSource,
                        monospaced: true
                    )
                }

                Divider()

                Button("刷新 PDF") {
                    model.refreshDrafts()
                }

                Button("在 Finder 中显示 PDF") {
                    model.revealDraftPDF()
                }

                Divider()

                Button("删除这份简历", role: .destructive) {
                    confirmDelete = true
                }
            } label: {
                Image(systemName: "ellipsis.circle")
                    .font(.system(size: 18))
            }
            .menuStyle(.borderlessButton)
            .fixedSize()
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 12)
    }

    @ViewBuilder
    private var readerBody: some View {
        if let data = model.draftPDFData {
            ZStack {
                Color(nsColor: .underPageBackgroundColor).opacity(0.58)

                PDFKitView(data: data)
                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                    .shadow(color: .black.opacity(0.16), radius: 12, x: 0, y: 5)
                    .padding(.horizontal, 24)
                    .padding(.vertical, 20)
            }
        } else if !model.draftStatus.isEmpty {
            ContentUnavailableView(
                "PDF 暂时打不开",
                systemImage: "exclamationmark.triangle",
                description: Text(model.draftStatus)
            )
        } else {
            ProgressView("正在读取 PDF…")
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private var templateName: String {
        model.templates.first(where: { $0.id == draft.templateID })?.name
            ?? draft.templateID
    }

    private var exportAlertPresented: Binding<Bool> {
        Binding(
            get: { exportedFile != nil },
            set: { presented in
                if !presented {
                    exportedFile = nil
                }
            }
        )
    }
}

private struct ReadOnlyDraftDetail: Identifiable {
    let id = UUID()
    let title: String
    let text: String
    let monospaced: Bool
}

private struct ReadOnlyDraftSheet: View {
    let detail: ReadOnlyDraftDetail
    let close: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text(detail.title)
                    .font(.headline)
                Spacer()
                Button("关闭", action: close)
                    .keyboardShortcut(.cancelAction)
            }
            .padding(16)

            Divider()

            ScrollView {
                Text(detail.text)
                    .font(
                        detail.monospaced
                            ? .system(size: 12, design: .monospaced)
                            : .system(size: 13)
                    )
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(18)
            }
            .background(Color(nsColor: .textBackgroundColor))
        }
        .frame(minWidth: 620, minHeight: 480)
    }
}
