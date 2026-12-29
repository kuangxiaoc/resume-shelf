import SwiftUI
import UniformTypeIdentifiers
import ResumeCore

struct TemplateWorkspace: View {
    @EnvironmentObject private var model: AppModel
    @State private var showFolderImporter = false
    @State private var confirmRemove = false

    var body: some View {
        VStack(spacing: 0) {
            PanelHeader(
                title: "模板库",
                subtitle: "左侧选模板，右侧看 PDF；模板只负责样式"
            ) {
                if let template = model.selectedTemplate, !template.isBuiltin {
                    Button(role: .destructive) {
                        confirmRemove = true
                    } label: {
                        Image(systemName: "trash")
                    }
                    .buttonStyle(.borderless)
                    .help("移除用户模板")
                }

                Button {
                    model.validateSelectedTemplate()
                } label: {
                    Label(model.isLoadingTemplate ? "验证中…" : "验证", systemImage: "checkmark.seal")
                }
                .buttonStyle(.bordered)
                .disabled(model.selectedTemplateID == nil || model.isLoadingTemplate)

                Button {
                    showFolderImporter = true
                } label: {
                    Label(model.isAddingTemplate ? "正在验证…" : "添加模板", systemImage: "folder.badge.plus")
                }
                .buttonStyle(.borderedProminent)
                .disabled(model.isAddingTemplate)
            }

            Divider()

            HSplitView {
                templateList
                    .frame(minWidth: 235, idealWidth: 280, maxWidth: 330)
                PreviewPane()
                    .frame(minWidth: 330, idealWidth: 460, maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .fileImporter(
            isPresented: $showFolderImporter,
            allowedContentTypes: [.folder],
            allowsMultipleSelection: false
        ) { result in
            if case .success(let urls) = result, let url = urls.first {
                model.addTemplate(from: url)
            } else if case .failure(let error) = result {
                model.alertMessage = error.localizedDescription
            }
        }
        .alert("移除用户模板？", isPresented: $confirmRemove) {
            Button("移除", role: .destructive) {
                model.removeSelectedTemplate()
            }
            Button("取消", role: .cancel) {}
        } message: {
            Text("将删除本地模板文件夹。内置 default 模板不会被删除。")
        }
    }

    private var templateList: some View {
        VStack(spacing: 0) {
            HStack {
                Text("\(model.templates.count) 个模板")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Spacer()
                Button {
                    model.reloadTemplates()
                } label: {
                    Image(systemName: "arrow.clockwise")
                }
                .buttonStyle(.borderless)
                .help("重新读取模板目录")
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 9)

            Divider()

            if model.templates.isEmpty {
                ContentUnavailableView(
                    "没有可用模板",
                    systemImage: "doc.richtext",
                    description: Text("添加包含 template.json、resume.cls、example.tex 的文件夹。")
                )
            } else {
                ScrollView {
                    LazyVStack(spacing: 4) {
                        ForEach(model.templates) { template in
                            TemplateRow(
                                template: template,
                                isSelected: model.selectedTemplateID == template.id
                            ) {
                                model.selectTemplate(template.id)
                            }
                        }
                    }
                    .padding(7)
                }
            }
        }
        .background(Color(nsColor: .underPageBackgroundColor).opacity(0.35))
    }

}
private struct TemplateRow: View {
    let template: TemplateInfo
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text(template.name)
                        .font(.system(size: 13, weight: .medium))
                        .lineLimit(1)
                    Spacer()
                    Text(template.isBuiltin ? "内置" : "用户")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
                Text(template.description)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 9)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(isSelected ? Color.accentColor.opacity(0.14) : Color.clear)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
