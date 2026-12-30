---
name: xiaocai-resume
description: 使用本机简历架 CLI 管理简历素材、查看或验证 LaTeX 模板，以及把 agent 编写的 .tex 渲染并存入 app 的 1 页 A4 简历书架。用于用户要求整理或更新简历素材、按岗位生成或修改简历、或管理简历书架时；不用于普通文档编辑。
---

# 简历架 / Resume Shelf

这是原生 CLI 的薄调用入口。接口以 `resume --help` 为准，不读取旧的 Node/YAML skill workflow，也不把 YAML 再当素材库。

## 找到工具

优先使用 PATH 中的 `resume`。找不到时，检查 `~/.local/bin/resume`；仍不存在就请用户打开“简历架.app”，点击左侧栏底部的“安装命令行工具”。开发仓库中也可以使用 `dist/bin/resume`，但仍不存在就按仓库 `README.md` 构建。不要调用旧的 `scripts/resume.mjs`。

## 素材

- 用 `resume material list` / `show` 读取事实；用 `add` / `update` / `attach` 写入。不要直接编辑 SQLite 文件。
- 新增或更新素材时按帮助把 JSON 从 stdin 或 `--json` 传入，并保留未涉及的已有字段。
- 如果问题出在素材事实或长期措辞，更新素材；如果只是这版简历的表达，不自动写回素材库，只修改当前 `.tex`。
- 删除是直接删除。只有用户明确要求删除某条素材时才执行。

## 生成或修改简历

1. 读取相关素材和当前模板的 `example.tex`。
2. 只根据素材中的事实选材、排序和改写，由 agent 自己编写 `.tex`。
3. 环境不确定，或编译报找不到 `xelatex`/宏包时，先调用 `resume doctor` 获取事实，再由你判断缺项和处理方式；不要擅自安装软件或修改系统环境。
4. 调用 `resume render`，并传入明确的 `--title`。结果默认只存入 app 内部书架，不需要 `--out`；只有用户明确要导出文件时再加。
5. 需要照片时，在 `.tex` 中声明 `\ResumePhoto{photo.jpg}` 或 `\ResumePhoto{photo.png}`，并给 `render` 传入 `--photo <本地文件|attachments/...>`；JPG/JPEG 会被命名为 `photo.jpg`，PNG 会被命名为 `photo.png`。不需要时不要添加照片。
6. 编译失败或超过 1 页 A4 时，读取错误并修改 `.tex` 后重试；优先删减低相关内容，不要靠极端缩小字号硬塞。
7. 告诉用户简历标题，让用户在 app 的“简历”书架里点“刷新”，再点封面进入阅读器。

同名 `render` 覆盖书架中的那份，不同标题新增一份；可用 `resume draft list` 查看现有简历，用 `resume draft delete <id>` 删除。素材变化不会自动重生成简历；只在用户要求时重新生成。不要添加源引用清单、素材 ID 清单或修订号，也不要在书架里新增版本历史。

同一份简历重渲染且未传 `--photo` 时，`render` 会复用 app 内已保存的照片；照片不会自动从素材库挑选。

## 模板

用 `resume template list/show/validate/add/remove` 管理模板。模板样式由本地文件维护，`example.tex` 必须能编译成 1 页 A4；不要擅自修改内置 `resume.cls`。
