<p align="center">
  <img src="docs/assets/app-icon.png" width="128" alt="简历架 App 图标">
</p>

# 简历架 / Resume Shelf

一个 macOS 原生的本地简历工作台：人用 GUI 管理长期素材、LaTeX 模板和简历书架，外部 agent 通过 CLI 读取素材、写 `.tex`，工具调用系统 `xelatex` 生成 1 页 A4 PDF。

它不是简历生成模型，也不内置 prompt。工具本身不调用模型、不联网、不常驻后台；外部依赖只有系统 LaTeX 和一个能执行命令的 agent。

App 显示名是“简历架”；CLI 命令仍为 `resume`，本地数据目录仍为 `~/Library/Application Support/XiaocaiResume`，保证已有素材和简历无需迁移。

## 界面预览

以下截图使用完全虚构的演示数据：12 份虚构候选人简历和 11 条虚构素材，不来自任何真实个人。

### 简历书架

![简历书架](docs/assets/resume-shelf.png)

### 素材库

![素材库](docs/assets/material-library.png)

## 边界

- 单用户、本地、自用；代码开源，别人可以自行构建。
- v1 只支持 macOS 14 及以上，不提供 Windows/Linux 适配层。
- SQLite 是素材的唯一真源；模板和附件保存在本地文件系统。
- 素材库只保存简历事实，不保存 JD 库、投递记录、面试笔记。
- 人通过 GUI 修改素材库并从简历书架阅读 PDF；agent 通过 CLI 写素材和简历。
- 人只阅读简历的 PDF、JD 和 `LaTeX`，不直接在界面里改简历文案。
- 素材变化不会自动修改已有简历，也不会生成源引用清单、修订号或失效关系。
- 简历按标题放在 app 内部的书架；同名重新 render 覆盖，不同标题新增。删除就是删除，没有归档、撤销、历史版本或自动备份。

## 环境

需要：

1. macOS 14+
2. Xcode Command Line Tools（Swift 6.1 环境已验证）
3. 系统 TeX Live：`xelatex`、`ctex`、`xeCJK`、`xeCJKfntef`、`zhnumber`
4. 默认模板使用 macOS 自带的 `Hiragino Sans GB`

macOS 安装 TeX Live 示例：

```bash
brew install --cask mactex
```

或安装 BasicTeX 后补中文宏包：

```bash
brew install --cask basictex
sudo tlmgr install collection-langchinese enumitem footmisc
```

确认命令可用：

```bash
/Library/TeX/texbin/xelatex --version
```

可以通过 `XELATEX` 环境变量指定其他 `xelatex` 路径。

## 构建与运行

在仓库根目录执行：

```bash
swift build
swift test
```

CLI：

```bash
swift run resume --help
```

原生 app：

```bash
bash scripts/build-app.sh release
open "dist/简历架.app"
```

打包后的 `简历架.app` 已经包含 GUI、CLI 和模板资源。长期使用只需要把
`dist/简历架.app` 移到“应用程序”；首次打开 app 后，点击左侧栏底部的
“安装命令行工具”，它会在 `~/.local/bin/resume` 建立指向当前 app 的链接。
之后 agent 就可以直接运行 `resume`。如果以后移动了 app，再点一次即可更新链接。

构建脚本仍会在开发目录生成一份独立 CLI：

```bash
dist/bin/resume --help
```

也可以直接运行 SwiftUI executable：

```bash
swift run ResumeApp
```

`scripts/build-app.sh` 会把 GUI、`Contents/Helpers/resume`、`Info.plist`、App 图标和默认模板资源一起放进 `dist/简历架.app`，并做本地 ad-hoc 签名。关闭最后一个窗口后进程退出。

生成可分发的 DMG：

```bash
bash scripts/build-dmg.sh release
```

输出为 `dist/简历架-<版本号>.dmg`，里面是 `简历架.app` 和“应用程序”快捷入口。当前由本地 ad-hoc 签名，不含 Developer ID 签名和 Apple 公证；从网络下载这份 DMG 的 Mac 第一次打开时，需要在“系统设置 → 隐私与安全性”里点“仍要打开”。DMG 本身只是分发容器，不改变 app 数据目录或 CLI 的工作方式。

## 首次使用

### GUI

素材库和简历书架都不重复占用右侧预览；只有模板库保留右侧 PDF 预览：

```text
素材库：    [ 导航 ] [ 素材列表 | 阅读 / 编辑 ]
模板库：    [ 导航 ] [ 模板列表 | PDF 预览 ]
简历：      [ 导航 ] [ 书架 -> 点封面进入阅读器 ]
```

- **素材库**：默认先阅读，列表只看标题和正文摘要；点“编辑”后才出现输入框，日常主要改标题和正文。类型、标签、附件与完整扩展字段收在筛选或“更多设置”里，不需要先面对 JSON；“更多信息”和“更多设置”的整行都可点击展开。空库不会自动写入虚构数据；可以显式点击“载入虚构示例”，加载六条基线样本。
- **模板库**：左侧查看内置和用户模板，右侧直接看 `example.tex` 编译出的 PDF；顶部可验证、从本地文件夹添加或移除用户模板。中间不保留模板详情栏，模板文件本身用 Finder/编辑器维护。
- **简历**：像 Apple Books 一样用 PDF 第一页做封面，点开进入只读阅读器。阅读器里的“导出”按钮会直接复制到 macOS 默认“下载”目录，重名时自动加序号。需要改措辞时，在外部 agent 对话里反馈；agent 重新 render 后点“刷新”。
- **命令行工具**：左侧栏底部的“安装命令行工具”是一次性入口，只创建 `~/.local/bin/resume` 软链；不会安装后台服务，也不会自动反复运行。

### 迁移旧 `profile.yaml`

旧 YAML 只作为一次性迁移输入，不会成为运行时主存储。迁移不会修改原文件：

```bash
resume import-yaml /path/to/profile.yaml
```

默认只允许导入到空素材库。只有在明确要丢弃现有素材时，才使用：

```bash
resume import-yaml /path/to/profile.yaml --replace
```

迁移会把 `meta`、教育、经历、项目、技能、奖项、开源、论文、补充素材和未知顶层章节映射为通用素材；任意嵌套字段尽量保留在 `fields`，引用的本地附件复制到应用数据目录。

## 数据位置

默认根目录：

```text
~/Library/Application Support/XiaocaiResume/
├── resume.sqlite
├── attachments/
├── templates/
└── drafts/
    └── <resume-id>/
        ├── resume.tex
        ├── jd.txt
        ├── photo.jpg        # 可选；PNG 保存为 photo.png
        └── resume.pdf
```

开发和测试可以隔离到临时目录：

```bash
XIAOCAI_RESUME_HOME=/tmp/xiaocai-resume-dev swift run resume material list
```

SQLite 保存素材和简历书架元数据。模板目录、附件文件、每份简历的源文件、可选照片和 PDF 都保存在 app 数据目录。`render --out` 只是额外导出副本，可以省略。

## CLI

成功时 `stdout` 只输出 JSON；失败时 `stderr` 输出 JSON，并返回非零状态。`resume --help` 是 agent 的接口说明，运行 CLI 不依赖 skill。可选的薄入口放在 `skills/xiaocai-resume/SKILL.md`，只帮助 agent 发现工具和遵守流程，不重复定义命令参数。

```bash
resume material list [--type <type>] [--tag <tag>] [--query <text>]
resume material show <id>
resume material add [--json <file>]
resume material update <id> [--json <file>]
resume material delete <id>
resume material attach <id> <file>

resume template list
resume template show <id>
resume template validate <id|path> [--preview <pdf>]
resume template add <folder>
resume template remove <id>

resume render --template <id> --tex <file> [--jd <file>] [--title <text>] [--draft <id>] [--out <pdf>] [--photo <file|attachments/...>]
resume draft list
resume draft show [id]
resume draft delete <id>

resume doctor
resume sample load
resume import-yaml <profile.yaml> [--replace]
```

`material add` / `material update` 未传 `--json` 时从 stdin 读 JSON。输入只需要包含要写的字段：

```json
{
  "type": "project",
  "title": "Storyplay",
  "content": "- SQLite 管理工程状态\n- CLI 调用本地工具",
  "fields": {
    "period": "2026.01—至今",
    "role": "个人项目"
  },
  "tags": ["agent", "video"],
  "attachments": []
}
```

`fields` 是任意 JSON 对象，不要求固定 schema。

`render` 默认只写入 app 内部的简历书架，`--out` 可选。标题相同会覆盖已有简历，不同标题会新增一份；已有简历可用 `--draft <id>` 精确更新。删除立即生效，不保留恢复副本。

`--photo` 可选，支持 JPG/PNG。编译时会统一命名为 `photo.jpg`（JPG/JPEG）或 `photo.png`（PNG），并随简历保存到 app 数据目录；同一份简历重渲染且不传 `--photo` 时复用已有照片。`attachments/...` 会解析到 app 的内部附件目录，其他值按本地文件路径解析。

`resume doctor` 只报告环境事实：`xelatex` 路径和版本、`kpsewhich` 是否可用，以及内置模板常用宏包是否存在。它不安装软件、不修改环境，也不替 agent 判断怎么处理；agent 根据 JSON 结果决定是否需要让用户补装 TeX Live 或缺失宏包。

## 外部 Agent 流程

Agent 的职责：

1. 用 `resume material list/show` 读取事实库。
2. 用 `resume template show <id>` 查看模板示例。
3. 根据 JD 选材、改写并自己写一份 `.tex`。
4. 调用 `resume render`，把 1 页 A4 简历放进 app 书架。

渲染只读取模板、`.tex` 和可选 JD，不读取或修改素材库。模板验证、临时编译目录、页数和 A4 检查都在工具内完成；失败不会写出最终 PDF。

Agent 最后只需要调用确定性渲染命令：

```bash
resume render \
  --template default \
  --tex /path/to/draft.tex \
  --jd /path/to/jd.txt \
  --photo attachments/photo.jpg \
  --title "全栈开发工程师"
```

成功结果包含 `pages`、页面尺寸、简历 ID、app 内部 PDF 路径和可选导出路径。工具不会自动缩字号、删内容或改写文案。

## 模板格式

用户模板就是一个本地文件夹：

```text
my-template/
├── template.json
├── resume.cls
├── example.tex
└── assets/
```

`template.json`：

```json
{
  "name": "我的单栏模板",
  "description": "简短说明"
}
```

要求：

- 文件夹名就是模板 ID，只能使用字母、数字、点、下划线和连字符。
- `resume.cls` 和 `example.tex` 必须存在。
- `example.tex` 必须是合成内容，不能包含个人真实信息。
- 添加模板和手工验证都会编译 `example.tex`，要求 1 页 A4。
- 添加成功后复制到 `~/Library/Application Support/XiaocaiResume/templates/<id>/`。
- 内置 `default` 模板只读，不能删除。

模板只负责样式，不决定素材选择。切换模板时，agent 应参考新模板的 `example.tex` 重写 `.tex`。

内置 `default` 模板提供两个可选宏：`\ResumeHeadline{...}` 在联系方式下方显示求职方向，`\ResumePhoto{photo.jpg}` 在标题区域右上角显示照片。使用照片时同时传入 `resume render --photo <file>`；不声明 `\ResumePhoto` 时保持无照片版式。

## 测试

```bash
swift test
```

回归测试使用系统 `xelatex`，覆盖：

- SQLite 素材 CRUD、搜索/标签过滤和任意 JSON 字段
- 六条合成示例及自定义类型 `talk`
- 内置模板验证、1 页 A4 尺寸
- 多份简历书架、同名覆盖、指定 ID 更新、直接删除
- 可选照片保存、同名重渲染复用和随草稿删除
- 旧 `current` 简历迁移到书架
- 渲染成功、可选外部导出、输出目录只留 PDF
- LaTeX 编译失败和两页 PDF 不落盘
- 用户模板添加、验证、移除
- 旧 YAML 的嵌套事实和附件迁移

## 仓库中的旧实现

根目录 `SKILL.md`、`scripts/resume.mjs`、`contracts/` 和根目录 `templates/` 是从旧 skill 演进时保留的历史入口，供旧文档和迁移参考。新的 macOS app、Swift CLI 和 `ResumeCore` 不依赖它们；运行时不需要 Node.js。新的可选薄 skill 在 `skills/xiaocai-resume/SKILL.md`，它不是运行时依赖，也不保存用户数据。

默认模板中的 `resume.cls` 来源于 Feng Kaiyu 的 `resume` class，原署名保留在 class 文件中。项目整体使用 MIT License，见 `LICENSE`。
