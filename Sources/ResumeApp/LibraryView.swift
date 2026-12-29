import ResumeCore
import SwiftUI
import UniformTypeIdentifiers

struct LibraryWorkspace: View {
    @EnvironmentObject private var model: AppModel

    var body: some View {
        VStack(spacing: 0) {
            PanelHeader(
                title: "素材库",
                subtitle: "先看内容和措辞，需要时再编辑；复杂数据留给 agent"
            ) {
                Button {
                    model.reloadMaterials()
                } label: {
                    Label("刷新", systemImage: "arrow.clockwise")
                }
                .buttonStyle(.borderless)
                .help("重新读取素材库；未保存的编辑会保留")

                Button {
                    model.startNewMaterial()
                } label: {
                    Label("新建素材", systemImage: "plus")
                }
                .buttonStyle(.borderedProminent)
            }

            Divider()

            HStack(spacing: 0) {
                MaterialListPane()
                    .frame(minWidth: 235, idealWidth: 270, maxWidth: 320)
                Divider()
                MaterialEditorPane()
                    .frame(minWidth: 360, maxWidth: .infinity, maxHeight: .infinity)
            }
        }
    }
}

private struct MaterialListPane: View {
    @EnvironmentObject private var model: AppModel
    @State private var showFilters = false

    private var hasActiveFilter: Bool {
        !model.materialTypeFilter.isEmpty || !model.materialTagFilter.isEmpty
    }

    var body: some View {
        VStack(spacing: 0) {
            VStack(spacing: 9) {
                searchField
                filterBar
                if showFilters {
                    filterPickers
                }
            }
            .padding(12)

            Divider()

            listContent
        }
        .background(Color(nsColor: .underPageBackgroundColor).opacity(0.35))
    }

    private var searchField: some View {
        HStack(spacing: 7) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(.secondary)
            TextField("搜索素材", text: $model.materialSearch)
                .textFieldStyle(.plain)
            if !model.materialSearch.isEmpty {
                Button {
                    model.materialSearch = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 7)
        .background(
            RoundedRectangle(cornerRadius: 8)
                .fill(Color(nsColor: .controlBackgroundColor))
        )
    }

    private var filterBar: some View {
        HStack(spacing: 8) {
            Button {
                withAnimation(.easeInOut(duration: 0.15)) {
                    showFilters.toggle()
                }
            } label: {
                Label(
                    hasActiveFilter ? "筛选（已启用）" : "筛选",
                    systemImage: "line.3.horizontal.decrease.circle"
                )
            }
            .buttonStyle(.plain)
            .foregroundStyle(hasActiveFilter ? Color.accentColor : Color.secondary)

            if hasActiveFilter {
                Button("清除") {
                    model.materialTypeFilter = ""
                    model.materialTagFilter = ""
                }
                .buttonStyle(.plain)
                .font(.caption)
            }

            Spacer()

            Text("\(model.filteredMaterials.count) 条")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .font(.caption)
    }

    private var filterPickers: some View {
        HStack {
            Picker("类型", selection: $model.materialTypeFilter) {
                Text("全部类型").tag("")
                ForEach(model.availableTypes, id: \.self) { type in
                    Text(materialTypeLabel(type)).tag(type)
                }
            }
            .labelsHidden()
            .frame(maxWidth: .infinity)

            Picker("标签", selection: $model.materialTagFilter) {
                Text("全部标签").tag("")
                ForEach(model.availableTags, id: \.self) { tag in
                    Text(tag).tag(tag)
                }
            }
            .labelsHidden()
            .frame(maxWidth: .infinity)
        }
    }

    @ViewBuilder
    private var listContent: some View {
        if model.materials.isEmpty {
            VStack(spacing: 12) {
                Image(systemName: "tray")
                    .font(.system(size: 28))
                    .foregroundStyle(.secondary)
                Text("素材库还是空的")
                    .font(.headline)
                Text("可以新建素材，或明确载入六条虚构示例。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                Button("载入虚构示例") {
                    model.loadSampleMaterials()
                }
                .buttonStyle(.bordered)
            }
            .padding(24)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if model.filteredMaterials.isEmpty {
            ContentUnavailableView(
                "没有匹配素材",
                systemImage: "magnifyingglass",
                description: Text("换一个搜索词，或清除筛选。")
            )
        } else {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 3) {
                    ForEach(model.materialGroups, id: \.type) { group in
                        Text(materialTypeLabel(group.type))
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                            .padding(.horizontal, 12)
                            .padding(.top, 10)
                            .padding(.bottom, 3)

                        ForEach(group.items) { material in
                            MaterialRow(
                                material: material,
                                isSelected: !model.isCreatingMaterial &&
                                    model.selectedMaterialID == material.id
                            ) {
                                model.selectMaterial(material.id)
                            }
                        }
                    }
                }
                .padding(.bottom, 10)
            }
        }
    }
}

private struct MaterialRow: View {
    let material: ResumeCore.Material
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Text(material.title)
                        .font(.system(size: 13, weight: .medium))
                        .lineLimit(1)
                    Spacer(minLength: 4)
                    if !material.attachments.isEmpty {
                        Image(systemName: "paperclip")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                }
                Text(
                    materialSnippet(material.content).isEmpty
                        ? "没有正文"
                        : materialSnippet(material.content)
                )
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(1)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .fill(isSelected ? Color.accentColor.opacity(0.14) : Color.clear)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .padding(.horizontal, 6)
    }
}

private struct MaterialEditorPane: View {
    @EnvironmentObject private var model: AppModel
    @State private var showAttachmentImporter = false
    @State private var confirmDelete = false
    @State private var showMoreRead = false
    @State private var showMoreEdit = false
    @State private var showRawJSON = false

    private var hasActiveEditor: Bool {
        model.isCreatingMaterial || model.selectedMaterialID != nil
    }

    private var tags: [String] {
        model.editor.tagsText
            .components(separatedBy: CharacterSet(charactersIn: ",，\n"))
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
    }

    private var hasMoreInfo: Bool {
        !tags.isEmpty ||
            !model.editor.attachments.isEmpty ||
            !model.editor.supplementalFieldKeys.isEmpty
    }

    var body: some View {
        Group {
            if hasActiveEditor {
                if model.isEditingMaterial {
                    editingView
                } else {
                    readingView
                }
            } else {
                ContentUnavailableView(
                    "选择一条素材",
                    systemImage: "sidebar.left",
                    description: Text("先阅读内容和措辞；点“编辑”后才出现输入框。")
                )
            }
        }
        .fileImporter(
            isPresented: $showAttachmentImporter,
            allowedContentTypes: [.item],
            allowsMultipleSelection: false
        ) { result in
            if case .success(let urls) = result, let url = urls.first {
                model.attachFile(url)
            } else if case .failure(let error) = result {
                model.alertMessage = error.localizedDescription
            }
        }
        .alert("直接删除这条素材？", isPresented: $confirmDelete) {
            Button("删除", role: .destructive) {
                model.deleteSelectedMaterial()
            }
            Button("取消", role: .cancel) {}
        } message: {
            Text("确认后立即从 SQLite 删除，不保留归档、撤销或恢复副本。")
        }
    }

    private var readingView: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                readingHeader
                Divider()
                readingContent

                if !model.editor.primaryFieldRows.isEmpty {
                    keyFactsReadOnly
                }

                if hasMoreInfo {
                    moreInfo
                }

                Text("默认只显示简历会用到的内容。扩展资料收在“更多信息”里，agent 仍可通过 CLI 管理完整数据。")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
            .padding(18)
        }
    }

    private var readingHeader: some View {
        HStack(alignment: .top, spacing: 12) {
            VStack(alignment: .leading, spacing: 7) {
                Text(model.editor.title.isEmpty ? "未命名素材" : model.editor.title)
                    .font(.system(size: 20, weight: .semibold))
                    .textSelection(.enabled)
                Text(materialTypeLabel(model.editor.type))
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(
                        Capsule()
                            .fill(Color.accentColor.opacity(0.10))
                    )
            }
            Spacer()
            Button {
                model.beginEditingMaterial()
            } label: {
                Label("编辑", systemImage: "pencil")
            }
            .buttonStyle(.bordered)

            Button(role: .destructive) {
                confirmDelete = true
            } label: {
                Image(systemName: "trash")
            }
            .buttonStyle(.borderless)
            .help("直接删除素材")
        }
    }

    private var readingContent: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("正文")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
            if model.editor.content.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                Text("还没有正文")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            } else if let markdown = try? AttributedString(markdown: model.editor.content) {
                Text(markdown)
                    .font(.system(size: 14))
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                Text(model.editor.content)
                    .font(.system(size: 14))
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    private var keyFactsReadOnly: some View {
        VStack(alignment: .leading, spacing: 9) {
            Text("关键信息")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
            VStack(spacing: 7) {
                ForEach(model.editor.primaryFieldRows) { row in
                    HStack(alignment: .top, spacing: 10) {
                        Text(materialFieldLabel(row.key))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .frame(width: 72, alignment: .leading)
                        Text(row.value)
                            .font(.system(size: 13))
                            .textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
            }
            .padding(11)
            .background(
                RoundedRectangle(cornerRadius: 8)
                    .fill(Color(nsColor: .controlBackgroundColor))
            )
        }
    }

    private var moreInfo: some View {
        VStack(alignment: .leading, spacing: 0) {
            ExpandableSectionHeader(
                title: "更多信息",
                summary: moreInfoSummary,
                isExpanded: $showMoreRead
            )

            if showMoreRead {
                VStack(alignment: .leading, spacing: 14) {
                    if !tags.isEmpty {
                        readOnlyGroup(title: "标签") {
                            Text(tags.map { "#\($0)" }.joined(separator: "  "))
                                .font(.caption)
                                .textSelection(.enabled)
                        }
                    }

                    if !model.editor.attachments.isEmpty {
                        readOnlyGroup(title: "附件") {
                            VStack(spacing: 6) {
                                ForEach(model.editor.attachments, id: \.self) { reference in
                                    attachmentRow(reference, editable: false)
                                }
                            }
                        }
                    }

                    if !model.editor.supplementalFieldKeys.isEmpty {
                        readOnlyGroup(title: "补充资料") {
                            VStack(alignment: .leading, spacing: 11) {
                                ForEach(model.editor.supplementalFieldKeys, id: \.self) { key in
                                    if let value = model.editor.parsedFields[key] {
                                        VStack(alignment: .leading, spacing: 4) {
                                            Text(materialFieldLabel(key))
                                                .font(.caption.weight(.medium))
                                            MaterialFieldValueView(value: value)
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
                .padding(.top, 12)
            }
        }
    }

    private var moreInfoSummary: String {
        var parts: [String] = []
        if !model.editor.supplementalFieldKeys.isEmpty {
            parts.append("\(model.editor.supplementalFieldKeys.count) 项补充资料")
        }
        if !tags.isEmpty {
            parts.append("标签")
        }
        if !model.editor.attachments.isEmpty {
            parts.append("附件")
        }
        return parts.joined(separator: " · ")
    }

    private func readOnlyGroup<Content: View>(
        title: String,
        @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
            content()
        }
    }

    private var editingView: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 17) {
                editingHeader

                fieldBlock(title: "标题") {
                    TextField("一句话说明这条素材", text: $model.editor.title)
                        .font(.system(size: 16, weight: .medium))
                        .textFieldStyle(.roundedBorder)
                }

                fieldBlock(
                    title: "正文",
                    hint: "直接改措辞；Markdown 或纯文本都可以"
                ) {
                    TextEditor(text: $model.editor.content)
                        .font(.system(size: 14))
                        .scrollContentBackground(.hidden)
                        .padding(8)
                        .frame(minHeight: 230)
                        .background(
                            RoundedRectangle(cornerRadius: 8)
                                .fill(Color(nsColor: .textBackgroundColor))
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 8)
                                .stroke(Color(nsColor: .separatorColor).opacity(0.6))
                        )
                }

                if !model.editor.primaryFieldRows.isEmpty {
                    keyFactsEditor
                }

                moreSettings
            }
            .padding(18)
        }
    }

    private var editingHeader: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            VStack(alignment: .leading, spacing: 3) {
                Text(model.editor.isNew ? "新建素材" : "编辑素材")
                    .font(.system(size: 18, weight: .semibold))
                Text(
                    model.hasUnsavedMaterialChanges
                        ? "有未保存修改"
                        : "修改标题和正文即可，其他内容按需展开"
                )
                .font(.caption)
                .foregroundStyle(model.hasUnsavedMaterialChanges ? Color.orange : Color.secondary)
            }
            Spacer()
            Button("取消") {
                model.cancelEditingMaterial()
            }
            .buttonStyle(.bordered)

            Button {
                model.saveMaterial()
            } label: {
                Label("保存", systemImage: "checkmark")
            }
            .buttonStyle(.borderedProminent)
            .keyboardShortcut("s", modifiers: .command)
        }
    }

    private var keyFactsEditor: some View {
        fieldBlock(
            title: "关键信息",
            hint: "时间、角色、学校等常用字段可直接改"
        ) {
            VStack(spacing: 8) {
                ForEach(model.editor.primaryFieldRows) { row in
                    HStack(spacing: 9) {
                        Text(materialFieldLabel(row.key))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .frame(width: 72, alignment: .leading)
                        TextField("", text: fieldBinding(row.key))
                            .textFieldStyle(.roundedBorder)
                    }
                }
            }
            .padding(11)
            .background(
                RoundedRectangle(cornerRadius: 8)
                    .fill(Color(nsColor: .controlBackgroundColor))
            )
        }
    }

    private var moreSettings: some View {
        VStack(alignment: .leading, spacing: 0) {
            ExpandableSectionHeader(
                title: "更多设置",
                summary: "类型、标签、附件和完整 JSON",
                isExpanded: $showMoreEdit
            )

            if showMoreEdit {
                VStack(alignment: .leading, spacing: 16) {
                    treeField(
                        title: "类型",
                        hint: "供分组和 agent 使用，普通改名通常不用动"
                    ) {
                        TextField("project / experience / talk…", text: $model.editor.type)
                            .textFieldStyle(.roundedBorder)
                    }

                    treeField(
                        title: "标签",
                        hint: "用逗号分隔"
                    ) {
                        TextField("agent, python, backend", text: $model.editor.tagsText)
                            .textFieldStyle(.roundedBorder)
                    }

                    attachmentsEditor

                    DisclosureGroup(isExpanded: $showRawJSON) {
                        TextEditor(text: $model.editor.fieldsText)
                            .font(.system(size: 12, design: .monospaced))
                            .scrollContentBackground(.hidden)
                            .padding(8)
                            .frame(minHeight: 160)
                            .background(
                                RoundedRectangle(cornerRadius: 8)
                                    .fill(Color(nsColor: .textBackgroundColor))
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 8)
                                    .stroke(Color(nsColor: .separatorColor).opacity(0.6))
                            )
                            .padding(.top, 8)
                    } label: {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("完整扩展字段（JSON）")
                                .fontWeight(.medium)
                            Text("通常不用改；保留给 agent 或高级使用")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
                .padding(.top, 14)
            }
        }
    }

    private var attachmentsEditor: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("附件")
                        .fontWeight(.medium)
                    Text("添加时会先保存当前修改")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Button {
                    showAttachmentImporter = true
                } label: {
                    Label("添加附件", systemImage: "paperclip")
                }
                .buttonStyle(.borderless)
            }

            if model.editor.attachments.isEmpty {
                Text("没有附件")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else {
                ForEach(Array(model.editor.attachments.enumerated()), id: \.offset) { index, reference in
                    attachmentRow(reference, editable: true, index: index)
                }
            }
        }
    }

    private func attachmentRow(
        _ reference: String,
        editable: Bool,
        index: Int? = nil
    ) -> some View {
        HStack(spacing: 8) {
            Image(systemName: "paperclip")
                .foregroundStyle(.secondary)
            Text(URL(fileURLWithPath: reference).lastPathComponent)
                .font(.system(size: 12))
                .lineLimit(1)
                .help(reference)
            Spacer()
            Button("打开") {
                model.openAttachment(reference)
            }
            .buttonStyle(.borderless)
            Button("Finder") {
                model.revealAttachment(reference)
            }
            .buttonStyle(.borderless)
            if editable, let index {
                Button(role: .destructive) {
                    model.removeAttachment(at: index)
                } label: {
                    Image(systemName: "minus.circle")
                }
                .buttonStyle(.borderless)
                .help("移除附件引用；保存后生效")
            }
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 7)
        .background(
            RoundedRectangle(cornerRadius: 7)
                .fill(Color(nsColor: .controlBackgroundColor))
        )
    }

    private func fieldBinding(_ key: String) -> Binding<String> {
        Binding(
            get: {
                model.editor.primaryFieldRows
                    .first(where: { $0.key == key })?.value ?? ""
            },
            set: { value in
                model.editor.setPrimaryField(key: key, value: value)
            }
        )
    }

    private func fieldBlock<Content: View>(
        title: String,
        hint: String? = nil,
        @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline, spacing: 7) {
                Text(title)
                    .fontWeight(.medium)
                if let hint {
                    Text(hint)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            content()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func treeField<Content: View>(
        title: String,
        hint: String? = nil,
        @ViewBuilder content: () -> Content
    ) -> some View {
        fieldBlock(title: title, hint: hint, content: content)
    }
}

private struct ExpandableSectionHeader: View {
    let title: String
    let summary: String
    @Binding var isExpanded: Bool

    var body: some View {
        Button {
            withAnimation(.easeInOut(duration: 0.15)) {
                isExpanded.toggle()
            }
        } label: {
            HStack(spacing: 8) {
                Image(systemName: "chevron.right")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .rotationEffect(.degrees(isExpanded ? 90 : 0))
                    .frame(width: 26, height: 26)

                Text(title)
                    .fontWeight(.medium)

                if !summary.isEmpty {
                    Text(summary)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                }

                Spacer(minLength: 0)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
        .accessibilityValue(isExpanded ? "已展开" : "已折叠")
    }
}
