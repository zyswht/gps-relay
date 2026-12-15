// generate_icon.swift — 生成 AppIcon（深蓝底 + 绿色定位箭头 + 白色内圆）
// macOS 命令行运行：swift generate_icon.swift
// 输出 AppIcon.appiconset + Contents.json，供 xcodebuild 引用

import AppKit
import CoreGraphics

let sizes: [(Int, String)] = [(1024, "icon-1024"), (180, "icon-180"), (120, "icon-120"), (80, "icon-80"), (40, "icon-40")]
let outDir = "AppIcon.appiconset"
try? FileManager.default.createDirectory(atPath: outDir, withIntermediateDirectories: true)

func drawIcon(_ size: Int) -> NSImage {
    let img = NSImage(size: NSSize(width: size, height: size))
    img.lockFocus()
    let rect = CGRect(x: 0, y: 0, width: size, height: size)

    // 深蓝渐变背景
    let colors = [NSColor(calibratedRed: 0.05, green: 0.10, blue: 0.18, alpha: 1).cgColor,
                  NSColor(calibratedRed: 0.08, green: 0.16, blue: 0.28, alpha: 1).cgColor] as CFArray
    if let grad = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: [0, 1]) {
        let ctx = NSGraphicsContext.current!.cgContext
        ctx.saveGState()
        ctx.addEllipse(in: rect)
        ctx.clip()
        ctx.drawLinearGradient(grad, start: CGPoint(x: 0, y: CGFloat(size)), end: CGPoint(x: CGFloat(size), y: 0), options: [])
        ctx.restoreGState()
    }

    let s = CGFloat(size)
    let c = s / 2.0

    // 定位箭头（大头针形状）：圆头 + 尖尾
    let pinHeadR = s * 0.22
    let headCy = s * 0.42
    let pinGreen = NSColor(calibratedRed: 0.20, green: 0.78, blue: 0.45, alpha: 1)
    pinGreen.setFill()
    let headRect = CGRect(x: c - pinHeadR, y: headCy - pinHeadR, width: pinHeadR * 2, height: pinHeadR * 2)
    NSBezierPath(ovalIn: headRect).fill()
    // 尾巴三角
    let tail = NSBezierPath()
    tail.move(to: NSPoint(x: c - pinHeadR * 0.75, y: headCy - pinHeadR * 0.28))
    tail.line(to: NSPoint(x: c + pinHeadR * 0.75, y: headCy - pinHeadR * 0.28))
    tail.line(to: NSPoint(x: c, y: s * 0.14))
    tail.close()
    tail.fill()

    // 中心白点
    let dotR = s * 0.075
    NSColor.white.setFill()
    let dotRect = CGRect(x: c - dotR, y: headCy - dotR, width: dotR * 2, height: dotR * 2)
    NSBezierPath(ovalIn: dotRect).fill()

    // 卫星信号弧线（右上两道弧）
    let signalColor = NSColor(calibratedRed: 0.35, green: 0.85, blue: 0.60, alpha: 0.9)
    signalColor.setStroke()
    for (i, mult) in [0.16, 0.24].enumerated() {
        let r = s * CGFloat(mult)
        let arcCenter = CGPoint(x: s * 0.78, y: s * 0.80)
        let path = NSBezierPath()
        path.appendArc(withCenter: NSPoint(x: arcCenter.x, y: arcCenter.y), radius: r, startAngle: 200, endAngle: 250, clockwise: false)
        path.lineWidth = s * 0.022
        path.stroke()
    }

    img.unlockFocus()
    return img
}

// 生成 PNG
var jsonEntries: [[String: Any]] = []
for (px, name) in sizes {
    let img = drawIcon(px)
    let tiff = img.tiffRepresentation!
    let rep = NSBitmapImageRep(data: tiff)!
    let png = rep.representation(using: .png, properties: [:])!
    let filename = "\(name).png"
    try? png.write(to: URL(fileURLWithPath: "\(outDir)/\(filename)"))
    let idiom = px == 1024 ? "ios-marketing" : "iphone"
    let scale = px == 1024 || px == 180 || px == 40 ? 2 : 2
    jsonEntries.append(["filename": filename, "idiom": idiom, "scale": "\(scale)px \(px)x\(px)" == "" ? 1 : (px == 120 ? 2 : 1)])
}

// Contents.json
let contents: [String: Any] = ["images": [
    ["filename": "icon-1024.png", "idiom": "ios-marketing", "scale": "1x"],
    ["filename": "icon-180.png", "idiom": "iphone", "scale": "3x"],
    ["filename": "icon-120.png", "idiom": "iphone", "scale": "2x"],
    ["filename": "icon-80.png", "idiom": "iphone", "scale": "2x"],
    ["filename": "icon-40.png", "idiom": "iphone", "scale": "1x"]
]]
let jsonData = try! JSONSerialization.data(withJSONObject: contents, options: .prettyPrinted)
try! jsonData.write(to: URL(fileURLWithPath: "\(outDir)/Contents.json"))
print("AppIcon generated: \(outDir)/")
