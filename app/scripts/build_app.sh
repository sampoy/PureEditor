#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
APP_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
DIST_DIR="$APP_DIR/dist"
APP_BUNDLE="$DIST_DIR/PureEditor.app"
CONTENTS="$APP_BUNDLE/Contents"
MACOS_DIR="$CONTENTS/MacOS"
RESOURCES_DIR="$CONTENTS/Resources"

echo "[1/4] Building PureEditor (release)..."
cd "$APP_DIR"
swift build -c release
BIN_PATH="$(swift build -c release --show-bin-path)/PureEditor"

echo "[2/4] Assembling PureEditor.app bundle..."
rm -rf "$APP_BUNDLE"
mkdir -p "$MACOS_DIR" "$RESOURCES_DIR"
cp "$BIN_PATH" "$MACOS_DIR/PureEditor"
cp "$APP_DIR/Resources/Info.plist" "$CONTENTS/Info.plist"

echo "[3/4] Generating macOS AppIcon.icns..."
ICONSET_DIR="$DIST_DIR/AppIcon.iconset"
rm -rf "$ICONSET_DIR"
mkdir -p "$ICONSET_DIR"

swift - "$ICONSET_DIR" <<'EOF'
import AppKit
import Foundation

let outDir = CommandLine.arguments[1]

func renderIcon(size: Int) -> NSImage {
    let s = CGFloat(size)
    let image = NSImage(size: NSSize(width: s, height: s))
    image.lockFocus()

    let inset = s * 0.08
    let rect = NSRect(x: inset, y: inset, width: s - inset * 2, height: s - inset * 2)
    let radius = rect.width * 0.225

    // Subtle soft shadow + rounded squircle base
    let path = NSBezierPath(roundedRect: rect, xRadius: radius, yRadius: radius)
    let bgGradient = NSGradient(
        starting: NSColor(srgbRed: 0.985, green: 0.988, blue: 0.996, alpha: 1.0),
        ending: NSColor(srgbRed: 0.92, green: 0.935, blue: 0.96, alpha: 1.0)
    )
    bgGradient?.draw(in: path, angle: -90)

    // Crisp inner border
    NSColor(srgbRed: 0.80, green: 0.83, blue: 0.88, alpha: 1.0).setStroke()
    path.lineWidth = max(1, s * 0.012)
    path.stroke()

    // Split-pane card inside icon
    let cardInset = s * 0.19
    let cardRect = NSRect(x: cardInset, y: cardInset, width: s - cardInset * 2, height: s - cardInset * 2)
    let cardRadius = cardRect.width * 0.14
    let cardPath = NSBezierPath(roundedRect: cardRect, xRadius: cardRadius, yRadius: cardRadius)

    NSGraphicsContext.saveGraphicsState()
    cardPath.addClip()

    // Left pane: subtle code tint
    NSColor(srgbRed: 0.955, green: 0.962, blue: 0.976, alpha: 1.0).setFill()
    NSRect(x: cardRect.minX, y: cardRect.minY, width: cardRect.width * 0.48, height: cardRect.height).fill()

    // Right pane: crisp pure white preview
    NSColor.white.setFill()
    NSRect(x: cardRect.minX + cardRect.width * 0.48, y: cardRect.minY, width: cardRect.width * 0.52, height: cardRect.height).fill()

    // Center divider
    NSColor(srgbRed: 0.84, green: 0.86, blue: 0.90, alpha: 1.0).setFill()
    NSRect(x: cardRect.minX + cardRect.width * 0.48, y: cardRect.minY, width: max(1, s * 0.012), height: cardRect.height).fill()

    // Left pane code lines (Apple Blue accent + neutral bars)
    let blue = NSColor(srgbRed: 0.0, green: 0.478, blue: 1.0, alpha: 1.0)
    let muted = NSColor(srgbRed: 0.58, green: 0.62, blue: 0.69, alpha: 0.85)
    let leftX = cardRect.minX + cardRect.width * 0.08
    let lineH = max(2, s * 0.028)

    blue.setFill()
    NSBezierPath(roundedRect: NSRect(x: leftX, y: cardRect.maxY - cardRect.height * 0.24, width: cardRect.width * 0.28, height: lineH * 1.15), xRadius: lineH / 2, yRadius: lineH / 2).fill()

    muted.setFill()
    for (idx, wRatio) in [0.32, 0.24, 0.30, 0.19].enumerated() {
        let y = cardRect.maxY - cardRect.height * (0.39 + CGFloat(idx) * 0.125)
        NSBezierPath(roundedRect: NSRect(x: leftX, y: y, width: cardRect.width * wRatio, height: lineH), xRadius: lineH / 2, yRadius: lineH / 2).fill()
    }

    // Right pane rendered preview heading & paragraph blocks
    let rightX = cardRect.minX + cardRect.width * 0.56
    NSColor(srgbRed: 0.11, green: 0.11, blue: 0.12, alpha: 0.92).setFill()
    NSBezierPath(roundedRect: NSRect(x: rightX, y: cardRect.maxY - cardRect.height * 0.26, width: cardRect.width * 0.32, height: lineH * 1.5), xRadius: lineH / 2, yRadius: lineH / 2).fill()

    // Accent quote bar on right pane
    blue.setFill()
    NSBezierPath(roundedRect: NSRect(x: rightX, y: cardRect.maxY - cardRect.height * 0.58, width: max(2, s * 0.018), height: cardRect.height * 0.22), xRadius: 2, yRadius: 2).fill()

    NSColor(srgbRed: 0.11, green: 0.11, blue: 0.12, alpha: 0.30).setFill()
    for (idx, wRatio) in [0.27, 0.22, 0.30].enumerated() {
        let y = cardRect.maxY - cardRect.height * (0.44 + CGFloat(idx) * 0.13)
        let xOff: CGFloat = idx < 2 ? cardRect.width * 0.05 : 0
        NSBezierPath(roundedRect: NSRect(x: rightX + xOff, y: y, width: cardRect.width * wRatio, height: lineH), xRadius: lineH / 2, yRadius: lineH / 2).fill()
    }

    NSGraphicsContext.restoreGraphicsState()

    NSColor(srgbRed: 0.78, green: 0.81, blue: 0.87, alpha: 1.0).setStroke()
    cardPath.lineWidth = max(1, s * 0.01)
    cardPath.stroke()

    image.unlockFocus()
    return image
}

let sizes = [
    ("icon_16x16.png", 16),
    ("icon_16x16@2x.png", 32),
    ("icon_32x32.png", 32),
    ("icon_32x32@2x.png", 64),
    ("icon_128x128.png", 128),
    ("icon_128x128@2x.png", 256),
    ("icon_256x256.png", 256),
    ("icon_256x256@2x.png", 512),
    ("icon_512x512.png", 512),
    ("icon_512x512@2x.png", 1024)
]

for (name, px) in sizes {
    let img = renderIcon(size: px)
    if let tiff = img.tiffRepresentation,
       let rep = NSBitmapImageRep(data: tiff),
       let png = rep.representation(using: .png, properties: [:]) {
        let target = URL(fileURLWithPath: outDir).appendingPathComponent(name)
        try png.write(to: target)
    }
}
EOF

iconutil -c icns "$ICONSET_DIR" -o "$RESOURCES_DIR/AppIcon.icns"
rm -rf "$ICONSET_DIR"

echo "[4/5] Ad-hoc signing PureEditor.app..."
codesign --force --deep --sign - "$APP_BUNDLE"

VERSION="$(/usr/libexec/PlistBuddy -c "Print :CFBundleShortVersionString" "$CONTENTS/Info.plist")"
RELEASES_DIR="$APP_DIR/../html/releases"
ZIP_PATH="$RELEASES_DIR/PureEditor-${VERSION}-macOS.zip"
echo "[5/5] Packaging Cloudflare release archive ($ZIP_PATH)..."
mkdir -p "$RELEASES_DIR"
rm -f "$ZIP_PATH"
ditto -c -k --sequesterRsrc --keepParent "$APP_BUNDLE" "$ZIP_PATH"

echo "Built successfully:"
echo "  App: $APP_BUNDLE"
echo "  Zip: $ZIP_PATH"
