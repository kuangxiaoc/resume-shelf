import SwiftUI
import ResumeCore

struct PreviewPane: View {
    @EnvironmentObject private var model: AppModel

    var body: some View {
        VStack(spacing: 0) {
            previewHeader
            Divider()
            previewBody
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .background(Color(nsColor: .underPageBackgroundColor).opacity(0.45))
    }

    private var previewHeader: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text("模板预览")
                    .font(.system(size: 15, weight: .semibold))
                Text(model.selectedTemplate?.name ?? "未选择模板")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            Spacer()
            Image(systemName: "doc.text.magnifyingglass")
                .foregroundStyle(.secondary)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
    }

    @ViewBuilder
    private var previewBody: some View {
        if let data = model.templatePreviewData {
            PDFKitView(data: data)
        } else if model.isLoadingTemplate {
            VStack(spacing: 12) {
                ProgressView()
                Text("正在用系统 xelatex 验证 example.tex")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
        } else {
            ContentUnavailableView(
                "没有模板预览",
                systemImage: "doc.richtext",
                description: Text(model.templateStatus.isEmpty ? "选择模板后会自动验证并预览。" : model.templateStatus)
            )
        }
    }
}
