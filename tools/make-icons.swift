// Draws the Safety Curtain, Curtain Up and Curtain Down app icons and writes:
//   assets/SafetyCurtain.icns, CurtainUp.icns, CurtainDown.icns   (used by build.sh)
//   assets/safety-curtain.png, curtain-up.png, curtain-down.png  (512px, for the site and README)
// Run from the repo root:  swift tools/make-icons.swift
// The .icns files are committed, so you only need this to change the artwork.
import AppKit

func color(_ hex: UInt32, _ a: CGFloat = 1) -> CGColor {
    CGColor(red: CGFloat((hex >> 16) & 0xff) / 255, green: CGFloat((hex >> 8) & 0xff) / 255,
            blue: CGFloat(hex & 0xff) / 255, alpha: a)
}

// kind: "up" (arrow up, curtain raised), "down" (arrow down, curtain closed), "brand" (no arrow, curtain nearly closed)
func icon(size: Int, kind: String) -> Data {
    let up = kind == "up"
    let s = CGFloat(size)
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: size, pixelsHigh: size, bitsPerSample: 8,
                               samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                               colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    let g = NSGraphicsContext(bitmapImageRep: rep)!.cgContext
    let space = CGColorSpaceCreateDeviceRGB()

    // macOS icon grid: the tile is inset 10% and has a continuous-looking corner.
    let m = s * 0.1
    let tile = CGRect(x: m, y: m, width: s - 2 * m, height: s - 2 * m)
    let tilePath = CGPath(roundedRect: tile, cornerWidth: tile.width * 0.225, cornerHeight: tile.width * 0.225, transform: nil)

    g.saveGState()
    g.addPath(tilePath); g.clip()

    // What is behind the curtain: a wallpaper (dusk sky and a sun).
    let sky = CGGradient(colorsSpace: space, colors: [color(0xff9a56), color(0xe2557a), color(0x5b3a9e), color(0x1c1f4a)] as CFArray,
                         locations: [0, 0.35, 0.7, 1])!
    g.drawLinearGradient(sky, start: CGPoint(x: 0, y: tile.minY), end: CGPoint(x: 0, y: tile.maxY), options: [])
    g.setFillColor(color(0xffe3a3, 0.95))
    let sunR = tile.width * 0.10
    g.fillEllipse(in: CGRect(x: tile.midX - sunR, y: tile.minY + tile.height * 0.15 - sunR, width: 2 * sunR, height: 2 * sunR))

    // The curtain. Down: it covers everything. Up: it is gathered at the top.
    let pleats = 6
    let w = tile.width / CGFloat(pleats)
    let bottom = up ? tile.maxY - tile.height * 0.34 : (kind == "brand" ? tile.minY + tile.height * 0.26 : tile.minY - w)
    let curtain = CGMutablePath()
    curtain.addRect(CGRect(x: tile.minX, y: bottom, width: tile.width, height: tile.maxY - bottom))
    for i in 0..<pleats {   // scalloped hem
        curtain.addEllipse(in: CGRect(x: tile.minX + CGFloat(i) * w, y: bottom - w * 0.32, width: w, height: w * 0.64))
    }
    g.saveGState()
    g.addPath(curtain); g.clip()
    g.setFillColor(color(0x0b0b0e)); g.fill(tile.insetBy(dx: -w, dy: -w))
    let fold = CGGradient(colorsSpace: space, colors: [color(0xffffff, 0.0), color(0xffffff, 0.10), color(0xffffff, 0.0)] as CFArray,
                          locations: [0, 0.5, 1])!
    for i in 0..<pleats {   // soft highlight down the middle of each fold
        let x = tile.minX + CGFloat(i) * w
        g.saveGState()
        g.clip(to: CGRect(x: x, y: tile.minY - w, width: w, height: tile.height + 2 * w))
        g.drawLinearGradient(fold, start: CGPoint(x: x, y: 0), end: CGPoint(x: x + w, y: 0), options: [])
        g.restoreGState()
    }
    g.restoreGState()

    // Rail the curtain hangs from.
    g.setFillColor(color(0x2b2b33))
    g.fill(CGRect(x: tile.minX, y: tile.maxY - tile.height * 0.07, width: tile.width, height: tile.height * 0.07))

    // Arrow: which way this app moves the curtain.
    if kind != "brand" {
    let cx = tile.midX, cy = tile.minY + tile.height * (up ? 0.43 : 0.42)
    let a = tile.width * 0.14
    let dir: CGFloat = up ? 1 : -1
    g.setLineWidth(max(1, s * 0.05)); g.setLineCap(.round); g.setLineJoin(.round)
    g.setShadow(offset: .zero, blur: s * 0.02, color: color(0x000000, 0.55))
    g.setStrokeColor(color(0xffffff))
    g.move(to: CGPoint(x: cx - a, y: cy - dir * a * 0.5))
    g.addLine(to: CGPoint(x: cx, y: cy + dir * a * 0.5))
    g.addLine(to: CGPoint(x: cx + a, y: cy - dir * a * 0.5))
    g.strokePath()
    }
    g.restoreGState()

    // Hairline edge so the dark tile reads on a dark Dock.
    g.addPath(tilePath)
    g.setStrokeColor(color(0xffffff, 0.14)); g.setLineWidth(max(1, s * 0.006)); g.strokePath()

    return rep.representation(using: .png, properties: [:])!
}

let fm = FileManager.default
for (name, kind) in [("CurtainUp", "up"), ("CurtainDown", "down"), ("SafetyCurtain", "brand")] {
    let set = "assets/\(name).iconset"
    try? fm.removeItem(atPath: set)
    try! fm.createDirectory(atPath: set, withIntermediateDirectories: true)
    for base in [16, 32, 128, 256, 512] {
        try! icon(size: base, kind: kind).write(to: URL(fileURLWithPath: "\(set)/icon_\(base)x\(base).png"))
        try! icon(size: base * 2, kind: kind).write(to: URL(fileURLWithPath: "\(set)/icon_\(base)x\(base)@2x.png"))
    }
    let p = Process()
    p.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
    p.arguments = ["-c", "icns", set, "-o", "assets/\(name).icns"]
    try! p.run(); p.waitUntilExit()
    let png = ["up": "assets/curtain-up.png", "down": "assets/curtain-down.png", "brand": "assets/safety-curtain.png"][kind]!
    try! icon(size: 512, kind: kind).write(to: URL(fileURLWithPath: png))
    try? fm.removeItem(atPath: set)
}
print("wrote the three .icns files and PNG previews in assets/")
