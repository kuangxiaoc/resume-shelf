import ResumeCore
import SwiftUI

func materialTypeLabel(_ type: String) -> String {
    switch type {
    case "profile":
        return "个人信息"
    case "summary":
        return "个人总结"
    case "education":
        return "教育"
    case "experience":
        return "经历"
    case "project":
        return "项目"
    case "skill":
        return "技能"
    case "award":
        return "奖项"
    case "open_source":
        return "开源"
    case "publication":
        return "论文 / 专利"
    case "attachment":
        return "附件"
    case "talk":
        return "分享"
    case "other", "":
        return "其他"
    default:
        return type
    }
}

func materialFieldLabel(_ key: String) -> String {
    switch key {
    case "period":
        return "时间"
    case "role":
        return "角色"
    case "org", "company":
        return "组织"
    case "school":
        return "学校"
    case "degree":
        return "学历"
    case "major":
        return "专业"
    case "college":
        return "学院"
    case "direction":
        return "方向"
    case "category":
        return "分类"
    case "issuer":
        return "颁发方"
    case "year":
        return "年份"
    case "name":
        return "姓名"
    case "phone":
        return "电话"
    case "email":
        return "邮箱"
    case "city":
        return "城市"
    case "age":
        return "年龄"
    case "gender":
        return "性别"
    case "github":
        return "GitHub"
    case "availability":
        return "到岗时间"
    case "event":
        return "活动"
    case "date":
        return "日期"
    case "link":
        return "链接"
    case "status":
        return "状态"
    default:
        return key
    }
}

func materialSnippet(_ content: String, limit: Int = 56) -> String {
    let line = content
        .split(whereSeparator: \.isNewline)
        .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
        .first(where: { !$0.isEmpty }) ?? ""
    let cleaned = line.replacingOccurrences(
        of: #"^[-*]\s+"#,
        with: "",
        options: .regularExpression
    )
    let prefix = String(cleaned.prefix(limit))
    return cleaned.count > limit ? prefix + "…" : prefix
}

func prettyJSON(_ value: JSONValue) -> String {
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
    guard let data = try? encoder.encode(value),
          let text = String(data: data, encoding: .utf8) else {
        return ""
    }
    return text
}

struct MaterialFieldValueView: View {
    let value: JSONValue

    var body: some View {
        switch value {
        case .string(let text):
            Text(text)
                .font(.system(size: 12))
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
        case .number(let number):
            Text(
                number.rounded() == number
                    ? String(Int64(number))
                    : String(number)
            )
            .font(.system(size: 12))
            .textSelection(.enabled)
        case .bool(let flag):
            Text(flag ? "是" : "否")
                .font(.system(size: 12))
        case .null:
            Text("—")
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
        case .array(let values):
            VStack(alignment: .leading, spacing: 5) {
                ForEach(Array(values.enumerated()), id: \.offset) { _, item in
                    HStack(alignment: .top, spacing: 6) {
                        Text("•")
                        itemText(item)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        case .object:
            Text(prettyJSON(value))
                .font(.system(size: 11, design: .monospaced))
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(8)
                .background(
                    RoundedRectangle(cornerRadius: 6)
                        .fill(Color(nsColor: .controlBackgroundColor))
                )
        }
    }

    @ViewBuilder
    private func itemText(_ item: JSONValue) -> some View {
        switch item {
        case .string(let text):
            Text(text)
                .font(.system(size: 12))
                .textSelection(.enabled)
        default:
            Text(prettyJSON(item))
                .font(.system(size: 11, design: .monospaced))
                .textSelection(.enabled)
        }
    }
}
