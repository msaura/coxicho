// Renders the Coxicho app icon (black squircle + white sound bars) as an .iconset.
// Usage: swift tools/make-icon.swift <output.iconset>
import AppKit

let heights: [CGFloat] = [0.30, 0.52, 0.80, 1.0, 0.66, 0.44, 0.24]

func render(size: Int) -> Data {
    let s = CGFloat(size)
    let image = NSImage(size: NSSize(width: s, height: s), flipped: false) { rect in
        // macOS icon grid: artwork occupies ~82% of the canvas.
        let body = rect.insetBy(dx: s * 0.09, dy: s * 0.09)
        let squircle = NSBezierPath(roundedRect: body, xRadius: body.width * 0.225, yRadius: body.width * 0.225)

        let gradient = NSGradient(colors: [NSColor(white: 0.16, alpha: 1), NSColor(white: 0.02, alpha: 1)])!
        gradient.draw(in: squircle, angle: -90)

        let barWidth = body.width * 0.062
        let gap = body.width * 0.052
        let count = CGFloat(heights.count)
        let totalWidth = count * barWidth + (count - 1) * gap
        let maxHeight = body.height * 0.46
        var x = body.midX - totalWidth / 2
        NSColor.white.setFill()
        for h in heights {
            let barHeight = maxHeight * h
            let bar = NSRect(x: x, y: body.midY - barHeight / 2, width: barWidth, height: barHeight)
            NSBezierPath(roundedRect: bar, xRadius: barWidth / 2, yRadius: barWidth / 2).fill()
            x += barWidth + gap
        }
        return true
    }
    let rep = NSBitmapImageRep(data: image.tiffRepresentation!)!
    return rep.representation(using: .png, properties: [:])!
}

let out = CommandLine.arguments[1]
try FileManager.default.createDirectory(atPath: out, withIntermediateDirectories: true)
let variants: [(String, Int)] = [
    ("icon_16x16", 16), ("icon_16x16@2x", 32), ("icon_32x32", 32), ("icon_32x32@2x", 64),
    ("icon_128x128", 128), ("icon_128x128@2x", 256), ("icon_256x256", 256), ("icon_256x256@2x", 512),
    ("icon_512x512", 512), ("icon_512x512@2x", 1024),
]
for (name, size) in variants {
    try render(size: size).write(to: URL(fileURLWithPath: "\(out)/\(name).png"))
}
print("ok")
