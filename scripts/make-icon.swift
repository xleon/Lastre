#!/usr/bin/env swift
// Generates the app icon PNGs (Assets/AppIcon.iconset) from a Nerd Font glyph.
// Usage: swift scripts/make-icon.swift <font.ttf> [output-folder]
// Glyph: nf-md-weight (U+F05A1), white on a rounded square (#1F2433).
import CoreGraphics
import CoreText
import Foundation
import ImageIO
import UniformTypeIdentifiers

let codePoint: UInt32 = 0xF05A1
let glyphScale: CGFloat = 0.547
let tileScale: CGFloat = 824.0 / 1024.0
let radiusScale: CGFloat = 185.0 / 1024.0
// (file name, pixel size)
let variants: [(String, Int)] = [
    ("icon_16x16", 16), ("icon_16x16@2x", 32),
    ("icon_32x32", 32), ("icon_32x32@2x", 64),
    ("icon_128x128", 128), ("icon_128x128@2x", 256),
    ("icon_256x256", 256), ("icon_256x256@2x", 512),
    ("icon_512x512", 512), ("icon_512x512@2x", 1024),
]

func fail(_ message: String) -> Never {
    FileHandle.standardError.write(Data("error: \(message)\n".utf8))
    exit(1)
}

let args = CommandLine.arguments
guard args.count >= 2 else { fail("usage: make-icon.swift <font.ttf> [output-folder]") }
let fontURL = URL(fileURLWithPath: args[1])
let outputFolder = URL(fileURLWithPath: args.count > 2 ? args[2] : "Assets/AppIcon.iconset")

guard let descriptors = CTFontManagerCreateFontDescriptorsFromURL(fontURL as CFURL) as? [CTFontDescriptor],
      let descriptor = descriptors.first
else { fail("cannot load a font from \(fontURL.path)") }

// The code point is outside the BMP, so it takes two UTF-16 units.
let units = Array(String(UnicodeScalar(codePoint)!).utf16)
var glyphs = [CGGlyph](repeating: 0, count: units.count)
let probe = CTFontCreateWithFontDescriptor(descriptor, 100, nil)
guard CTFontGetGlyphsForCharacters(probe, units, &glyphs, units.count), glyphs[0] != 0 else {
    fail("the font has no glyph for U+\(String(codePoint, radix: 16, uppercase: true)) (is it a Nerd Font?)")
}
let glyph = glyphs[0]

func render(size: Int) -> CGImage {
    let canvas = CGFloat(size)
    guard let context = CGContext(
        data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: 0,
        space: CGColorSpace(name: CGColorSpace.sRGB)!,
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    ) else { fail("cannot create a \(size) px context") }

    let tileSide = canvas * tileScale
    let tile = CGRect(x: (canvas - tileSide) / 2, y: (canvas - tileSide) / 2, width: tileSide, height: tileSide)
    let radius = canvas * radiusScale
    context.setFillColor(CGColor(srgbRed: 0x1F / 255, green: 0x24 / 255, blue: 0x33 / 255, alpha: 1))
    context.addPath(CGPath(roundedRect: tile, cornerWidth: radius, cornerHeight: radius, transform: nil))
    context.fillPath()

    let font = CTFontCreateWithFontDescriptor(descriptor, canvas * glyphScale, nil)
    var g = glyph
    var box = CGRect.zero
    CTFontGetBoundingRectsForGlyphs(font, .default, &g, &box, 1)
    var position = CGPoint(x: canvas / 2 - box.midX, y: canvas / 2 - box.midY)
    context.setFillColor(CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 1))
    CTFontDrawGlyphs(font, &g, &position, 1, context)

    guard let image = context.makeImage() else { fail("cannot render \(size) px") }
    return image
}

// Render everything first so a failure leaves no partial output.
var rendered: [(URL, CGImage)] = []
for (name, size) in variants {
    rendered.append((outputFolder.appendingPathComponent("\(name).png"), render(size: size)))
}
do {
    try FileManager.default.createDirectory(at: outputFolder, withIntermediateDirectories: true)
} catch { fail("cannot create \(outputFolder.path): \(error.localizedDescription)") }
for (url, image) in rendered {
    guard let destination = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil)
    else { fail("cannot write \(url.path)") }
    CGImageDestinationAddImage(destination, image, nil)
    guard CGImageDestinationFinalize(destination) else { fail("cannot write \(url.path)") }
}
print("Wrote \(rendered.count) PNGs to \(outputFolder.path)")
