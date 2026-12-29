import Foundation

enum SyntheticSamples {
    static let materials: [Material] = [
        Material(
            id: "edu-zjnu",
            type: "education",
            title: "浙江师范大学 · 软件工程",
            content: "- GPA 3.8/4.0\n- 主修数据结构、数据库、软件工程",
            fields: [
                "school": .string("浙江师范大学"),
                "degree": .string("本科"),
                "period": .string("2022.09—2026.06")
            ],
            tags: ["education", "software-engineering"]
        ),
        Material(
            id: "exp-backend",
            type: "experience",
            title: "星河科技 · 后端实习生",
            content: "- 用 Python 实现任务接口\n- 定位并修复一次查询性能问题",
            fields: [
                "org": .string("星河科技"),
                "role": .string("后端实习生"),
                "period": .string("2025.06—2025.09")
            ],
            tags: ["backend", "python"]
        ),
        Material(
            id: "proj-storyplay",
            type: "project",
            title: "Storyplay 本地 AI 视频工作台",
            content: "- SQLite 管理工程状态\n- CLI 调用本地工具\n- LaTeX 输出分镜报告",
            fields: [
                "role": .string("个人项目"),
                "period": .string("2026.01—至今"),
                "link": .string("https://example.com")
            ],
            tags: ["agent", "video"]
        ),
        Material(
            id: "skill-core",
            type: "skill",
            title: "工程技能",
            content: "Python、Swift、SQLite、LaTeX、Shell",
            fields: [
                "category": .string("engineering")
            ],
            tags: ["engineering"]
        ),
        Material(
            id: "award-scholarship",
            type: "award",
            title: "国家奖学金",
            content: "2024 年国家奖学金",
            fields: [
                "issuer": .string("教育部"),
                "year": .string("2024")
            ],
            tags: ["award"]
        ),
        Material(
            id: "talk-agent",
            type: "talk",
            title: "本地 Agent 工程实践",
            content: "分享本地工具接入 agent 的边界和实践",
            fields: [
                "event": .string("校内技术分享"),
                "date": .string("2025.11"),
                "link": .string("https://example.com/talk")
            ],
            tags: ["agent", "talk"]
        )
    ]
}
