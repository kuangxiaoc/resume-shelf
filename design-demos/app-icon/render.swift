import AppKit

struct Direction {
    let file: String
    let name: String
    let note: String
}

let directions = [
    Direction(file: "a-resume-shelf", name: "简历架", note: "书架 · 最贴近现有产品"),
    Direction(file: "b-resume-booklet", name: "简历本", note: "纸页 · 更日常、更轻"),
    Direction(file: "c-resume-folio", name: "履历", note: "字标 · 更克制、更像工具")
]

let root = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
    .appendingPathComponent("design-demos/app-icon")
let output = root.appendingPathComponent("rendered", isDirectory: true)
try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)

func bitmap(width: Int, height: Int) -> (NSBitmapImageRep, CGContext) {
    let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil,
        pixelsWide: width,
        pixelsHigh: height,
        bitsPerSample: 8,
        samplesPerPixel: 4,
        hasAlpha: true,
        isPlanar: false,
        colorSpaceName: .deviceRGB,
        bytesPerRow: 0,
        bitsPerPixel: 0
    )!
    let context = NSGraphicsContext(bitmapImageRep: rep)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = context
    return (rep, context.cgContext)
}

func renderIcon(_ direction: Direction) throws -> NSImage {
    guard let source = NSImage(contentsOf: root.appendingPathComponent("\(direction.file).svg")) else {
        throw NSError(domain: "IconRender", code: 1)
    }
    let (rep, context) = bitmap(width: 1024, height: 1024)
    context.clear(CGRect(x: 0, y: 0, width: 1024, height: 1024))
    source.draw(
        in: CGRect(x: 0, y: 0, width: 1024, height: 1024),
        from: .zero,
        operation: .sourceOver,
        fraction: 1
    )
    NSGraphicsContext.restoreGraphicsState()
    guard let data = rep.representation(using: .png, properties: [:]) else {
        throw NSError(domain: "IconRender", code: 2)
    }
    try data.write(to: output.appendingPathComponent("\(direction.file).png"))
    return NSImage(data: data)!
}

func sheetRect(_ x: CGFloat, _ top: CGFloat, _ width: CGFloat, _ height: CGFloat) -> CGRect {
    CGRect(x: x, y: 760 - top - height, width: width, height: height)
}

func drawCentered(_ text: String, x: CGFloat, top: CGFloat, width: CGFloat, height: CGFloat, attributes: [NSAttributedString.Key: Any]) {
    let style = NSMutableParagraphStyle()
    style.alignment = .center
    var values = attributes
    values[.paragraphStyle] = style
    (text as NSString).draw(
        in: sheetRect(x, top, width, height),
        withAttributes: values
    )
}

let icons = try directions.map(renderIcon)
let (sheet, context) = bitmap(width: 1680, height: 760)
context.setFillColor(NSColor(calibratedWhite: 0.949, alpha: 1).cgColor)
context.fill(CGRect(x: 0, y: 0, width: 1680, height: 760))

let orange = NSColor(calibratedRed: 0.163, green: 0.345, blue: 0.333, alpha: 1)
let ink = NSColor(calibratedRed: 0.09, green: 0.11, blue: 0.13, alpha: 1)
let secondary = NSColor(calibratedWhite: 0.43, alpha: 1)

for (index, direction) in directions.enumerated() {
    let x = 68 + CGFloat(index) * 532
    icons[index].draw(
        in: sheetRect(x + 68, 44, 320, 320),
        from: .zero,
        operation: .sourceOver,
        fraction: 1
    )
    drawCentered(
        direction.name,
        x: x,
        top: 386,
        width: 456,
        height: 50,
        attributes: [
            .font: NSFont.systemFont(ofSize: 31, weight: .bold),
            .foregroundColor: ink
        ]
    )
    drawCentered(
        direction.note,
        x: x,
        top: 438,
        width: 456,
        height: 32,
        attributes: [
            .font: NSFont.systemFont(ofSize: 17, weight: .medium),
            .foregroundColor: secondary
        ]
    )
}

context.setFillColor(NSColor(calibratedRed: 0.11, green: 0.13, blue: 0.16, alpha: 1).cgColor)
context.addPath(CGPath(roundedRect: CGRect(x: 58, y: 58, width: 1564, height: 174), cornerWidth: 30, cornerHeight: 30, transform: nil))
context.fillPath()

for (index, _) in directions.enumerated() {
    let x = 68 + CGFloat(index) * 532 + 96
    icons[index].draw(in: sheetRect(x, 582, 108, 108), from: .zero, operation: .sourceOver, fraction: 1)
    icons[index].draw(in: sheetRect(x + 148, 614, 52, 52), from: .zero, operation: .sourceOver, fraction: 1)
}

NSGraphicsContext.restoreGraphicsState()
guard let data = sheet.representation(using: .png, properties: [:]) else {
    throw NSError(domain: "IconRender", code: 3)
}
try data.write(to: output.appendingPathComponent("directions.png"))
print(output.appendingPathComponent("directions.png").path)
