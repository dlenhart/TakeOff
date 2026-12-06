// Makes the menu bar template image from icon.png: the arrow-T becomes opaque, everything else transparent.
//
// In icon.png the arrow-T is a transparent cut-out of the blue rounded square (it looks white on a white page) and
// it runs out through the square's lower-left edge. So the shape is "transparent but inside the rounded square",
// with the square measured from the image. White pixels count as shape too, should a later icon.png draw it in white.
//
// Run by hand from the project root after icon.png changes:  swift Scripts/make-menu-bar-icon.swift
// Writes Resources/MenuBarIcon.png (18 x 18 px), Resources/MenuBarIcon@2x.png (36 x 36 px), and
// Sources/TakeOff/System/MenuBarIconData.swift, which embeds both so the app does no image processing at run time
// and finds the image both under `swift run` and in TakeOff.app.
import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

func fail(_ message: String) -> Never {
    FileHandle.standardError.write(Data("error: \(message)\n".utf8))
    exit(1)
}

let projectRoot = URL(filePath: FileManager.default.currentDirectoryPath, directoryHint: .isDirectory)
let sourceURL = projectRoot.appending(path: "icon.png")
let pointSize = 18
/// Space left around the silhouette inside the square, as a fraction of its side, so it does not touch the edges.
let paddingFraction = 0.04

guard
    let source = CGImageSourceCreateWithURL(sourceURL as CFURL, nil),
    let icon = CGImageSourceCreateImageAtIndex(source, 0, nil)
else { fail("cannot read \(sourceURL.path) (run from the project root)") }

let width = icon.width
let height = icon.height
let bytesPerRow = width * 4
let sRGB = CGColorSpace(name: CGColorSpace.sRGB)!

/// A context that owns its RGBA buffer, so the buffer outlives every call that draws into it.
func makePixelContext() -> (context: CGContext, pixels: UnsafeMutablePointer<UInt8>) {
    guard
        let context = CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: bytesPerRow, space: sRGB,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue),
        let data = context.data
    else { fail("cannot make a pixel buffer") }
    return (context, data.bindMemory(to: UInt8.self, capacity: height * bytesPerRow))
}

let (pixelContext, pixels) = makePixelContext()
pixelContext.draw(icon, in: CGRect(x: 0, y: 0, width: width, height: height))

/// Whether a pixel of the source is solid enough to be part of the blue square.
func isSolid(_ x: Int, _ y: Int) -> Bool { pixels[y * bytesPerRow + x * 4 + 3] >= 128 }

// The rounded square: its extent, then its corner radius from how far along each corner's diagonal it begins.
var squareMinimumX = width, squareMinimumY = height, squareMaximumX = -1, squareMaximumY = -1
for y in 0..<height {
    for x in 0..<width where isSolid(x, y) {
        squareMinimumX = min(squareMinimumX, x); squareMaximumX = max(squareMaximumX, x)
        squareMinimumY = min(squareMinimumY, y); squareMaximumY = max(squareMaximumY, y)
    }
}
guard squareMaximumX > squareMinimumX, squareMaximumY > squareMinimumY else { fail("icon.png has no solid square") }
let corners = [
    (squareMinimumX, squareMinimumY, 1, 1), (squareMaximumX, squareMinimumY, -1, 1),
    (squareMinimumX, squareMaximumY, 1, -1), (squareMaximumX, squareMaximumY, -1, -1),
]
let squareSide = min(squareMaximumX - squareMinimumX, squareMaximumY - squareMinimumY)
// A cut-out reaching a corner only lengthens that diagonal, so the shortest one belongs to a true corner.
let diagonalInset = corners.map { cornerX, cornerY, stepX, stepY in
    (0..<(squareSide / 2)).first { isSolid(cornerX + $0 * stepX, cornerY + $0 * stepY) } ?? squareSide / 2
}.min()!
let cornerRadius = Double(diagonalInset) / (1 - 1 / 2.0.squareRoot())
let centerX = Double(squareMinimumX + squareMaximumX + 1) / 2
let centerY = Double(squareMinimumY + squareMaximumY + 1) / 2
let halfWidth = Double(squareMaximumX + 1 - squareMinimumX) / 2
let halfHeight = Double(squareMaximumY + 1 - squareMinimumY) / 2
/// Pulled in from the square's outline, so its soft antialiased rim is not mistaken for cut-out.
let rimInset = 2.0

/// How much of the pixel lies inside the rounded square, shrunk by `rimInset`, from 0 to 1.
func squareCoverage(_ x: Int, _ y: Int) -> Double {
    let offsetX = abs(Double(x) + 0.5 - centerX) - (halfWidth - cornerRadius)
    let offsetY = abs(Double(y) + 0.5 - centerY) - (halfHeight - cornerRadius)
    let outside = (max(offsetX, 0) * max(offsetX, 0) + max(offsetY, 0) * max(offsetY, 0)).squareRoot()
    let signedDistance = outside + min(max(offsetX, offsetY), 0) - cornerRadius
    return min(max(0.5 - (signedDistance + rimInset), 0), 1)
}

// White is judged by the darkest channel: even the palest blue has a low red channel.
let blueCeiling = 170.0
let whiteFloor = 245.0
var mask = [UInt8](repeating: 0, count: width * height)
var minimumX = width, minimumY = height, maximumX = -1, maximumY = -1
for y in 0..<height {
    for x in 0..<width {
        let offset = y * bytesPerRow + x * 4
        let sourceAlpha = Double(pixels[offset + 3]) / 255
        let cutOut = (1 - sourceAlpha) * squareCoverage(x, y)
        // Unpremultiplied, so a soft edge does not read as dark.
        let darkestChannel = sourceAlpha > 0 ? Double(min(pixels[offset], pixels[offset + 1], pixels[offset + 2])) / sourceAlpha : 0
        let white = min(max((darkestChannel - blueCeiling) / (whiteFloor - blueCeiling), 0), 1) * sourceAlpha
        let alpha = UInt8((max(cutOut, white) * 255).rounded())
        mask[y * width + x] = alpha
        guard alpha >= 128 else { continue }
        minimumX = min(minimumX, x); maximumX = max(maximumX, x)
        minimumY = min(minimumY, y); maximumY = max(maximumY, y)
    }
}
guard maximumX >= minimumX else { fail("icon.png has no arrow-T shape") }
print("Square \(squareMinimumX)...\(squareMaximumX) x \(squareMinimumY)...\(squareMaximumY), corner radius \(Int(cornerRadius)) px; "
    + "shape \(minimumX)...\(maximumX) x \(minimumY)...\(maximumY)")

// Black with the mask as alpha: a template image uses only alpha, and black is what macOS expects of one.
let (maskContext, maskPixels) = makePixelContext()
for y in 0..<height {
    for x in 0..<width { maskPixels[y * bytesPerRow + x * 4 + 3] = mask[y * width + x] }
}
guard
    let fullMask = maskContext.makeImage(),
    // The buffer's rows run top to bottom, as do the bounds found above.
    let silhouette = fullMask.cropping(to: CGRect(
        x: minimumX, y: minimumY, width: maximumX - minimumX + 1, height: maximumY - minimumY + 1))
else { fail("cannot make the silhouette") }

func render(pixelSide: Int) -> Data {
    guard let context = CGContext(
        data: nil, width: pixelSide, height: pixelSide, bitsPerComponent: 8, bytesPerRow: 0, space: sRGB,
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
    else { fail("cannot make a \(pixelSide) px canvas") }
    context.interpolationQuality = .high
    let available = Double(pixelSide) * (1 - 2 * paddingFraction)
    let scale = min(available / Double(silhouette.width), available / Double(silhouette.height))
    let drawnWidth = Double(silhouette.width) * scale
    let drawnHeight = Double(silhouette.height) * scale
    context.draw(silhouette, in: CGRect(
        x: (Double(pixelSide) - drawnWidth) / 2, y: (Double(pixelSide) - drawnHeight) / 2, width: drawnWidth, height: drawnHeight))
    guard let image = context.makeImage() else { fail("cannot render \(pixelSide) px") }
    let data = NSMutableData()
    guard let destination = CGImageDestinationCreateWithData(data, UTType.png.identifier as CFString, 1, nil) else {
        fail("cannot encode PNG")
    }
    let dotsPerInch = 72.0 * Double(pixelSide) / Double(pointSize)
    CGImageDestinationAddImage(destination, image, [kCGImagePropertyDPIWidth: dotsPerInch, kCGImagePropertyDPIHeight: dotsPerInch] as CFDictionary)
    guard CGImageDestinationFinalize(destination) else { fail("cannot finalize PNG") }
    return data as Data
}

let oneX = render(pixelSide: pointSize)
let twoX = render(pixelSide: pointSize * 2)
do {
    try oneX.write(to: projectRoot.appending(path: "Resources/MenuBarIcon.png"))
    try twoX.write(to: projectRoot.appending(path: "Resources/MenuBarIcon@2x.png"))
    let swiftSource = """
        // Generated by Scripts/make-menu-bar-icon.swift from icon.png. Do not edit; run the script again instead.

        /// The menu bar silhouette as PNG data, the same bytes as Resources/MenuBarIcon.png and MenuBarIcon@2x.png.
        ///
        /// Embedded in the executable so it loads the same way under `swift run` and in TakeOff.app.
        enum MenuBarIconData {
            /// \(pointSize) x \(pointSize) pixels.
            static let oneXBase64 = "\(oneX.base64EncodedString())"
            /// \(pointSize * 2) x \(pointSize * 2) pixels.
            static let twoXBase64 = "\(twoX.base64EncodedString())"
        }

        """
    try swiftSource.write(to: projectRoot.appending(path: "Sources/TakeOff/System/MenuBarIconData.swift"), atomically: true, encoding: .utf8)
} catch {
    fail("cannot write the outputs: \(error)")
}
print("Wrote Resources/MenuBarIcon.png, Resources/MenuBarIcon@2x.png and Sources/TakeOff/System/MenuBarIconData.swift")
