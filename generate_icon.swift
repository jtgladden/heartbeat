#!/usr/bin/env swift
import AppKit

// Initialise AppKit so symbol rendering works
_ = NSApplication.shared

let W: CGFloat = 1024
let H: CGFloat = 1024
let cx = W / 2
let cy = H / 2

// ---------- helpers ----------

func makeBitmap() -> NSBitmapImageRep {
    NSBitmapImageRep(
        bitmapDataPlanes: nil,
        pixelsWide: Int(W), pixelsHigh: Int(H),
        bitsPerSample: 8, samplesPerPixel: 4,
        hasAlpha: true, isPlanar: false,
        colorSpaceName: .deviceRGB,
        bytesPerRow: 0, bitsPerPixel: 0
    )!
}

func save(_ rep: NSBitmapImageRep, to path: String) {
    let data = rep.representation(using: .png, properties: [:])!
    try! data.write(to: URL(fileURLWithPath: path))
    print("✓ \(path)")
}

func drawGradient(ctx: CGContext, top: CGColor, bottom: CGColor) {
    let cs  = CGColorSpaceCreateDeviceRGB()
    let g   = CGGradient(colorsSpace: cs, colors: [top, bottom] as CFArray, locations: [0, 1])!
    ctx.drawLinearGradient(g,
        start: CGPoint(x: 0, y: H), end: CGPoint(x: W, y: 0),
        options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
}

func drawHeart(ctx: CGContext, nsCtx: NSGraphicsContext,
               size: CGFloat, center: CGPoint,
               color: NSColor, glowAlpha: CGFloat) {
    let config = NSImage.SymbolConfiguration(pointSize: size, weight: .regular)
        .applying(NSImage.SymbolConfiguration(paletteColors: [color]))
    guard let img = NSImage(systemSymbolName: "heart.fill", accessibilityDescription: nil)?
        .withSymbolConfiguration(config) else {
        print("⚠️  Could not load heart symbol"); return
    }
    let sz   = img.size
    let rect = CGRect(x: center.x - sz.width/2, y: center.y - sz.height/2,
                      width: sz.width, height: sz.height)
    ctx.saveGState()
    ctx.setShadow(offset: .zero, blur: 90,
                  color: color.cgColor.copy(alpha: glowAlpha))
    img.draw(in: rect, from: .zero, operation: .sourceOver, fraction: 1.0)
    ctx.restoreGState()
}

let outDir = "/Users/jt_gladden/Dev/heartbeat/heartbeat/Assets.xcassets/AppIcon.appiconset"

// ---------- LIGHT / DARK icon (same design — app is always dark) ----------

let rose     = NSColor(red: 1.00, green: 0.43, blue: 0.57, alpha: 1)
let lavender = NSColor(red: 0.76, green: 0.52, blue: 0.98, alpha: 0.92)
let bgTop    = CGColor(red: 0.09, green: 0.07, blue: 0.16, alpha: 1)
let bgBottom = CGColor(red: 0.02, green: 0.01, blue: 0.05, alpha: 1)

for filename in ["AppIcon.png", "AppIcon-Dark.png"] {
    let rep   = makeBitmap()
    let nsCtx = NSGraphicsContext(bitmapImageRep: rep)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = nsCtx
    let ctx   = nsCtx.cgContext

    drawGradient(ctx: ctx, top: bgTop, bottom: bgBottom)

    // Rose heart (left)
    drawHeart(ctx: ctx, nsCtx: nsCtx,
              size: 290, center: CGPoint(x: cx - 190, y: cy),
              color: rose, glowAlpha: 0.70)

    // Lavender heart (right)
    drawHeart(ctx: ctx, nsCtx: nsCtx,
              size: 290, center: CGPoint(x: cx + 190, y: cy),
              color: lavender, glowAlpha: 0.55)

    NSGraphicsContext.restoreGraphicsState()
    save(rep, to: "\(outDir)/\(filename)")
}

// ---------- TINTED icon (monochrome — iOS will overlay system tint) ----------

let grey1 = NSColor(white: 0.88, alpha: 1)
let grey2 = NSColor(white: 0.60, alpha: 0.90)
let tBgTop    = CGColor(red: 0.15, green: 0.15, blue: 0.15, alpha: 1)
let tBgBottom = CGColor(red: 0.04, green: 0.04, blue: 0.04, alpha: 1)

let repT   = makeBitmap()
let nsCtxT = NSGraphicsContext(bitmapImageRep: repT)!
NSGraphicsContext.saveGraphicsState()
NSGraphicsContext.current = nsCtxT
let ctxT   = nsCtxT.cgContext

drawGradient(ctx: ctxT, top: tBgTop, bottom: tBgBottom)

drawHeart(ctx: ctxT, nsCtx: nsCtxT,
          size: 290, center: CGPoint(x: cx - 190, y: cy),
          color: grey1, glowAlpha: 0.5)

drawHeart(ctx: ctxT, nsCtx: nsCtxT,
          size: 290, center: CGPoint(x: cx + 190, y: cy),
          color: grey2, glowAlpha: 0.4)

NSGraphicsContext.restoreGraphicsState()
save(repT, to: "\(outDir)/AppIcon-Tinted.png")

print("Done.")
