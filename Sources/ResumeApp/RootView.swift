import SwiftUI

struct RootView: View {
    @EnvironmentObject private var model: AppModel

    var body: some View {
        HSplitView {
            SidebarView()
                .frame(minWidth: 172, idealWidth: 184, maxWidth: 210)

            Group {
                switch model.module {
                case .library:
                    LibraryWorkspace()
                case .templates:
                    TemplateWorkspace()
                case .draft:
                    DraftWorkspace()
                }
            }
            .frame(minWidth: 520, idealWidth: 700, maxWidth: .infinity, maxHeight: .infinity)
        }
        .background(Color(nsColor: .windowBackgroundColor))
        .alert(
            "操作没有完成",
            isPresented: Binding(
                get: { model.alertMessage != nil },
                set: { presented in
                    if !presented {
                        model.alertMessage = nil
                    }
                }
            )
        ) {
            Button("好", role: .cancel) {
                model.alertMessage = nil
            }
        } message: {
            Text(model.alertMessage ?? "")
        }
    }
}

private struct SidebarView: View {
    @EnvironmentObject private var model: AppModel
    @State private var commandLineNotice: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 4) {
                Text("简历架")
                    .font(.system(size: 18, weight: .bold, design: .rounded))
                Text("本地简历工作台")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 18)
            .padding(.top, 20)
            .padding(.bottom, 18)

            VStack(spacing: 6) {
                ForEach(AppModule.allCases) { module in
                    Button {
                        model.openModule(module)
                    } label: {
                        HStack(spacing: 10) {
                            Image(systemName: module.systemImage)
                                .font(.system(size: 15, weight: .medium))
                                .frame(width: 20)
                            Text(module.title)
                                .font(.system(size: 14, weight: .medium))
                            Spacer()
                        }
                        .foregroundStyle(model.module == module ? Color.accentColor : Color.primary)
                        .padding(.horizontal, 11)
                        .padding(.vertical, 9)
                        .background(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .fill(
                                    model.module == module
                                        ? Color.accentColor.opacity(0.13)
                                        : Color.clear
                                )
                        )
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 10)

            Spacer()

            Button {
                commandLineNotice = model.installCommandLineTool()
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: "terminal")
                        .font(.system(size: 13, weight: .medium))
                    VStack(alignment: .leading, spacing: 1) {
                        Text("安装命令行工具")
                            .font(.system(size: 12, weight: .medium))
                        Text("供外部 agent 使用")
                            .font(.system(size: 10))
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                }
                .padding(.horizontal, 9)
                .padding(.vertical, 7)
                .background(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(Color.primary.opacity(0.06))
                )
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .padding(.horizontal, 10)
            .padding(.bottom, 12)
            .help("把 resume 命令安装到 ~/.local/bin，供外部 agent 使用")
            .alert(
                "命令行工具",
                isPresented: Binding(
                    get: { commandLineNotice != nil },
                    set: { presented in
                        if !presented {
                            commandLineNotice = nil
                        }
                    }
                )
            ) {
                Button("好", role: .cancel) {
                    commandLineNotice = nil
                }
            } message: {
                Text(commandLineNotice ?? "")
            }

            VStack(alignment: .leading, spacing: 5) {
                Label("SQLite 本地存储", systemImage: "internaldrive")
                Label("无模型 · 无网络请求", systemImage: "checkmark.shield")
                Label("关闭窗口即退出", systemImage: "xmark.circle")
            }
            .font(.caption2)
            .foregroundStyle(.secondary)
            .padding(.horizontal, 18)
            .padding(.bottom, 18)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(.ultraThinMaterial)
    }
}

struct PanelHeader<Actions: View>: View {
    let title: String
    let subtitle: String
    @ViewBuilder let actions: () -> Actions

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 20, weight: .semibold))
                if !subtitle.isEmpty {
                    Text(subtitle)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            Spacer()
            actions()
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 14)
    }
}

extension PanelHeader where Actions == EmptyView {
    init(title: String, subtitle: String) {
        self.title = title
        self.subtitle = subtitle
        self.actions = { EmptyView() }
    }
}
