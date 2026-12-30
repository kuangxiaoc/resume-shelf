# 简历架 / Resume Shelf 理想基线样本（Golden Path）

- 日期：2026-12-29
- 状态：v1 基线；第一版必须完整跑通这条路径
- 原则：不在这个基线里的复杂能力默认不做

## 1. 一句话

一个 macOS 原生的本地简历工作台：人用 GUI 管理简历素材、模板和简历书架，外部 agent 用 CLI 读取素材、写 `.tex`，工具用系统 LaTeX 编译成 1 页 A4 PDF 并放进 app 内部书架。

## 2. 基线边界

- 单用户、本地、自用；代码开源，别人可以自行构建运行。
- 平台：macOS；v1 不做 Windows/Linux。
- 外部依赖：系统 LaTeX 和外部 agent。
- 主存储：SQLite；附件在文件系统；模板是本地文件夹。
- 工具不内置 AI、不联网、不后台常驻。
- Agent 写 LaTeX；工具只保存、编译、校验和输出 PDF。
- 可选薄 `resume-shelf` skill 只帮助 agent 发现 CLI 和遵守流程；运行时和接口契约都不依赖它。
- 不记录源引用清单、修订号或素材依赖。
- 素材变化不自动修改或重新生成已有简历；用户需要时自己让 agent 重新生成。
- 删除就是删除；不做归档、撤销、自动备份或恢复。
- 多份简历按标题并存；同名重新生成覆盖，不同标题新增，不保留历史版本。
- 正式安装只需要 `简历架.app`；CLI 和模板资源都在 app 内，用户在 app 里点一次“安装命令行工具”，把 `resume` 链接到 `~/.local/bin`。

## 3. 基线数据模型

### 3.1 素材

```json
{
  "id": "mat_xxx",
  "type": "project",
  "title": "Storyplay",
  "content": "Markdown 正文，可以写段落和 bullet",
  "fields": {
    "period": "2026.01—至今",
    "role": "个人项目",
    "link": "https://example.com"
  },
  "tags": ["agent", "video"],
  "attachments": ["attachments/xxx.pdf"]
}
```

- `type` 是自由文本，常用类型只是预设。
- `content` 用 Markdown，bullet 不单独建表。
- `fields` 是任意键值 JSON。
- 只有素材级稳定 ID，不做 bullet 级 ID。
- 没有 `status` 字段；删除即删除。

### 3.2 模板

```text
templates/default/
  template.json
  resume.cls
  example.tex
  assets/
```

- `template.json` 只写名称和说明。
- `example.tex` 必须存在，使用合成内容，编译后得到 1 页 A4。
- 模板只负责样式；agent 参考 `example.tex` 自己写简历 `.tex`。
- 添加模板：选择本地文件夹；工具编译 `example.tex`，通过后进入模板列表。
- 不做可视化模板编辑器、模板导出或分享。

### 3.3 简历书架

- 每份简历保存：标题、目标岗位/JD、模板 ID、agent 写的 `.tex`、PDF；使用照片时另存一份规范命名的照片副本。
- 简历不保存源引用清单、修订号或版本历史。
- 标题是书架中的名字；同名重新 render 覆盖，不同标题新增一份。
- PDF、`.tex` 和 JD 保存在 app 数据目录的 `drafts/<id>/`，不要求用户管理外部路径。
- 人只阅读 PDF，不直接编辑简历文案或 PDF。

## 4. 合成基线样本

人物：林舟（虚构，仅用于开源示例和测试）。

### 4.1 六条素材

| ID | type | title | fields | content 摘要 |
|---|---|---|---|---|
| `edu-zjnu` | `education` | 浙江师范大学 · 软件工程 | `{"school":"浙江师范大学","degree":"本科","period":"2022.09—2026.06"}` | GPA 3.8/4.0；主修数据结构、数据库、软件工程 |
| `exp-backend` | `experience` | 星河科技 · 后端实习生 | `{"org":"星河科技","role":"后端实习生","period":"2025.06—2025.09"}` | 用 Python 实现任务接口；定位并修复一次查询性能问题 |
| `proj-storyplay` | `project` | Storyplay 本地 AI 视频工作台 | `{"role":"个人项目","period":"2026.01—至今","link":"https://example.com"}` | SQLite 管理工程状态；CLI 调用本地工具；LaTeX 输出分镜报告 |
| `skill-core` | `skill` | 工程技能 | `{"category":"engineering"}` | Python、Swift、SQLite、LaTeX、Shell |
| `award-scholarship` | `award` | 国家奖学金 | `{"issuer":"教育部","year":"2024"}` | 2024 年国家奖学金 |
| `talk-agent` | `talk` | 本地 Agent 工程实践 | `{"event":"校内技术分享","date":"2025.11","link":"https://example.com/talk"}` | 分享本地工具接入 agent 的边界和实践 |

`talk` 是自定义类型，用来证明任意素材类型不需要迁移数据库。

### 4.2 默认模板

- ID：`default`
- 名称：经典单栏
- 示例：`example.tex` 使用虚构人物和合成内容，1 页 A4；模板支持可选 `\ResumeHeadline` 和 `\ResumePhoto`，示例本身不启用真实照片。

### 4.3 示例 JD

> Agent 应用工程实习生｜星河智能
> 要求：Python、SQLite、Agent workflow、评测意识、后端 API；有本地工具或 LaTeX 经验加分。

## 5. 基线界面

```text
素材库：    [ 导航 ] [ 素材列表 | 阅读 / 编辑 ]
模板库：    [ 导航 ] [ 模板列表 | PDF 预览 ]
简历：      [ 导航 ] [ 书架 -> 点封面进入阅读器 ]
```

### 素材库

- 按 `type` 分组展示；支持搜索和标签过滤。
- 列表主界面只显示标题和正文摘要；类型、标签筛选按需展开。
- 详情默认是阅读态，显示标题、类型、正文和关键信息；标签、附件与补充资料收在“更多信息”里。
- 点“编辑”后才出现输入框；日常直接改标题、正文和关键信息，类型、标签、附件与完整 JSON 收在“更多设置”里；“更多信息”和“更多设置”的整行都可点击展开。
- 不显示单独的右侧素材预览，避免重复占用空间。
- 删除前确认一次；确认后删除，不保留恢复副本。

### 模板库

- 模板列表展示名称、说明、内置/用户来源。
- 右侧预览 `example.tex` 生成的 PDF。
- 中间的路径和源码详情栏不保留；验证、添加和移除放在模板库顶部。
- 支持从本地文件夹添加模板；验证失败则不进入列表。
- 不做模板内编辑；模板文件用 Finder/编辑器修改，再点“验证”。

### 简历书架

- 书架用 PDF 第一页做封面，按网格展示标题和更新时间，像 Apple Books。
- 点封面进入只读 PDF 阅读器；JD、`LaTeX` 和删除放在次级菜单。
- 阅读器提供“导出”按钮，直接复制 PDF 到 macOS 默认“下载”目录；重名自动加序号。
- 简历文案和 PDF 都只读；不提供直接编辑入口。
- 人在外部 agent 对话里给修改意见，agent 修改 `.tex` 后重新调用工具。
- 同名重新 render 覆盖书架上那一份；不同标题新增封面。GUI 点“刷新”后更新书架。

## 6. 基线端到端流程

1. 用户构建并打开 macOS app；首次运行创建本地 SQLite 数据库。需要 agent 时，把 `简历架.app` 放进“应用程序”，点一次侧栏里的“安装命令行工具”。
2. 用户在“素材库”里看到六条示例素材，包括自定义类型 `talk`。
3. 用户发现 `proj-storyplay` 中一条措辞不妥，点“编辑”后直接修改正文并保存；保存后回到阅读态。
4. 用户在外部 agent 对话里给出示例 JD，说：“用 `default` 模板生成一版简历。”
5. Agent 调用 CLI 读取素材列表和模板示例，自己编写 `.tex`。
6. Agent 调用：

   ```bash
   resume render --template default --tex draft.tex --jd jd.txt --title "Agent 应用工程实习生"
   ```

7. 工具在临时目录调用系统 `xelatex`，检查编译错误和 1 页 A4；成功后把 PDF、`.tex` 和 JD 存进 app 内部书架。
8. 用户在“简历”书架点“刷新”，点新封面进入阅读器。如果措辞不妥，用户在 agent 对话里反馈；agent 修改 `.tex` 后再次调用工具。
9. 同名重新 render 覆盖书架中的那份，用户刷新后再次阅读；不同标题会新增一份。
10. 用户再改素材库时，旧简历不会自动变化；需要时让 agent 重新生成。
11. 用户在 GUI 删除一条素材，确认后即删除，不提供恢复。
12. 用户添加一个本地模板文件夹，工具编译 `example.tex`；通过后模板出现在列表中。

## 7. 基线验收

- 干净 clone 后可按 README 构建 macOS app 和 CLI；仓库没有真实个人数据。
- 可用 `scripts/build-dmg.sh` 生成 `dist/ResumeShelf-<版本号>.dmg`；DMG 包含 app 和“应用程序”快捷入口。
- `简历架.app` 内含 CLI 和模板资源；从 app 安装 `~/.local/bin/resume` 后，离开仓库目录也仍能使用。
- GUI 能先阅读、搜索素材，点“编辑”后修改，并在确认后删除六条示例素材；自定义类型 `talk` 正常显示。
- 素材库不显示重复的右侧预览；只有模板库显示常驻 PDF 预览。
- SQLite 是唯一主存储；YAML 只用于迁移输入或导出。
- 模板列表能显示 `default` 和新增模板；模板示例验证为 1 页 A4。
- Agent 能通过 CLI 读取素材、读取模板示例、写 `.tex` 并调用 `render`。
- 环境不确定时，agent 可以调用 `resume doctor` 获取 `xelatex`、版本和内置模板宏包的事实，并自行判断处理方式；GUI 不常驻检测环境。
- 安装可选薄 `resume-shelf` skill 后，agent 能找到同一个 CLI 并按同一流程调用；移除 skill 也不影响 CLI 功能。
- 生成结果为 1 页 A4 PDF；不传 `--out` 时也完整存进 app 内部书架。
- `--photo` 能把本地 JPG/PNG 随 `.tex` 一起编译并保存；同名重渲染未传照片时复用已有照片，删除简历时一起删除。
- 多份简历按标题并存；同名覆盖、不同标题新增，内部保存 `.tex` 和 JD。
- 书架用 PDF 第一页做封面；点封面进入只读阅读器。
- 阅读器“导出”按钮把 PDF 放到默认下载目录，重名不覆盖。
- 人不直接编辑简历或 PDF；GUI 中只有只读阅读器。
- 素材改动不触发自动重新生成；不保存源引用、修订号或依赖关系。
- 删除即删除；没有归档、撤销、自动备份、恢复或多版本历史。
- 关闭 GUI 后无后台进程；工具不联网、不调用模型。

## 8. 明确不在基线

- Windows/Linux 支持。
- 账号、云同步、多人协作、权限系统。
- 投递记录、JD 库、面试笔记、职位管理。
- 可视化模板编辑器、拖拽排版、模板市场、模板分享或导出。
- 多 profile、多素材库切换。
- 简历历史版本、素材历史、撤销、归档、自动备份、修订号、源引用清单。
- 自动触发 agent 重新生成。
- 内置 AI、AI 对话、模型 API 密钥管理。
- 全文搜索服务、向量数据库、复杂标签系统或文件夹体系。
