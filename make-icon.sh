#!/bin/bash
# Renders Resources/AppIcon.svg into Resources/AppIcon.icns and docs/icon.png.
# Run only when the SVG changes. Uses macOS built-in tools only.
set -euo pipefail
cd "$(dirname "$0")"

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
SET="$TMP/AppIcon.iconset"
mkdir -p "$SET" docs

cat > "$TMP/render.swift" <<'SWIFT'
import AppKit
let args = CommandLine.arguments
let image = NSImage(contentsOf: URL(fileURLWithPath: args[1]))!
let out = args[2]
// file name -> pixel size, as iconutil expects
let sizes: [(String, Int)] = [
    ("icon_16x16", 16), ("icon_16x16@2x", 32), ("icon_32x32", 32), ("icon_32x32@2x", 64),
    ("icon_128x128", 128), ("icon_128x128@2x", 256), ("icon_256x256", 256), ("icon_256x256@2x", 512),
    ("icon_512x512", 512), ("icon_512x512@2x", 1024),
]
for (name, px) in sizes {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: px, pixelsHigh: px, bitsPerSample: 8,
                               samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                               colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    image.draw(in: NSRect(x: 0, y: 0, width: px, height: px))
    NSGraphicsContext.restoreGraphicsState()
    try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: "\(out)/\(name).png"))
}
SWIFT

swift "$TMP/render.swift" Resources/AppIcon.svg "$SET"
iconutil -c icns "$SET" -o Resources/AppIcon.icns
cp "$SET/icon_256x256@2x.png" docs/icon.png
echo "Made Resources/AppIcon.icns and docs/icon.png"
