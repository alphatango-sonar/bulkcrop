// Checks on generated images. `swift run CropSelfTest [folder to keep the sample images in]`
import CoreGraphics
import CropCore
import Foundation
import ImageIO
import UniformTypeIdentifiers

var failures = 0
func check(_ ok: Bool, _ what: String) {
    print(ok ? "ok    \(what)" : "FAIL  \(what)")
    if !ok { failures += 1 }
}

/// Fake call: grey window, green shared content, blue participant strip on the right.
func fakeCall(_ w: Int, _ h: Int, to url: URL, type: UTType) {
    let c = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0,
                      space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
    let W = Double(w), H = Double(h)
    c.setFillColor(CGColor(srgbRed: 0.2, green: 0.2, blue: 0.2, alpha: 1)); c.fill(CGRect(x: 0, y: 0, width: W, height: H))
    c.setFillColor(CGColor(srgbRed: 0, green: 0.8, blue: 0, alpha: 1)); c.fill(CGRect(x: W * 0.05, y: H * 0.15, width: W * 0.7, height: H * 0.75))
    c.setFillColor(CGColor(srgbRed: 0, green: 0, blue: 0.9, alpha: 1)); c.fill(CGRect(x: W * 0.8, y: H * 0.15, width: W * 0.15, height: H * 0.75))
    let d = CGImageDestinationCreateWithURL(url as CFURL, type.identifier as CFString, 1, nil)!
    CGImageDestinationAddImage(d, c.makeImage()!, [kCGImagePropertyDPIWidth: 144, kCGImagePropertyDPIHeight: 144] as CFDictionary)
    precondition(CGImageDestinationFinalize(d))
}

func allGreen(_ img: CGImage) -> Bool {
    let c = CGContext(data: nil, width: img.width, height: img.height, bitsPerComponent: 8, bytesPerRow: img.width * 4,
                      space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
    c.draw(img, in: CGRect(x: 0, y: 0, width: img.width, height: img.height))
    let p = c.data!.assumingMemoryBound(to: UInt8.self)
    return stride(from: 0, to: img.width * img.height * 4, by: 4).allSatisfy { p[$0] < 30 && p[$0 + 1] > 170 && p[$0 + 2] < 30 }
}

let keep = CommandLine.arguments.count > 1
let dir = keep ? URL(fileURLWithPath: CommandLine.arguments[1])
    : FileManager.default.temporaryDirectory.appendingPathComponent("bulkcrop-\(UUID().uuidString)")
try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)

// Box maths
let content = CropBox(x: 0.05, y: 0.1, w: 0.7, h: 0.75)   // the green area, measured from the top
check(content.pixelRect(width: 2000, height: 1000) == CGRect(x: 100, y: 100, width: 1400, height: 750), "fractions map to whole pixels")
check(content.moved(dx: 5, dy: -5) == CropBox(x: 1 - 0.7, y: 0, w: 0.7, h: 0.75), "moving stops at the image edge")
let r = content.resized([.right, .bottom], dx: 9, dy: 9)
check(abs(r.x + r.w - 1) < 1e-9 && abs(r.y + r.h - 1) < 1e-9 && r.x == content.x, "resizing stops at the image edge")
check(content.resized(.left, dx: 9, dy: 0).w >= CropBox.minSide - 1e-9, "a box cannot be turned inside out")
check(CropBox(from: CGPoint(x: 0.9, y: 0.8), to: CGPoint(x: 0.1, y: -3)) .y == 0, "drawing backwards and outside is clamped")
check(CropBox(x: 1, y: 1, w: 0, h: 0).pixelRect(width: 10, height: 10).width >= 1, "a pixel rect is never empty")

// Files: same box, different sizes and formats
let sizes: [(String, Int, Int, UTType)] = [("call 1.png", 2000, 1000, .png), ("call 2.png", 2000, 1000, .png),
                                          ("call 10.png", 1600, 1200, .png), ("call 3.jpg", 2000, 1000, .jpeg)]
for s in sizes { fakeCall(s.1, s.2, to: dir.appendingPathComponent(s.0), type: s.3) }
try "x".write(to: dir.appendingPathComponent("notes.txt"), atomically: true, encoding: .utf8)
let files = ImageFile.expand([dir])
check(files.map(\.lastPathComponent) == ["call 1.png", "call 2.png", "call 3.jpg", "call 10.png"], "a folder gives its images in natural order")

let out = dir.appendingPathComponent("Cropped")
let before = try files.map { try Data(contentsOf: $0) }
for f in files {
    let o = try ImageFile.export(f, box: content, maxWidth: nil, into: out)
    let img = ImageFile.load(o)!, src = ImageFile.load(f)!
    let want = content.pixelRect(width: src.width, height: src.height)
    // Inset a little for JPEG, whose colours bleed at hard edges.
    let inner = f.pathExtension == "jpg" ? img.cropping(to: CGRect(x: 8, y: 8, width: img.width - 16, height: img.height - 16))! : img
    check(img.width == Int(want.width) && img.height == Int(want.height) && allGreen(inner), "\(f.lastPathComponent): only the content is left")
}
let first = CGImageSourceCopyPropertiesAtIndex(CGImageSourceCreateWithURL(out.appendingPathComponent("call 1.png") as CFURL, nil)!, 0, nil) as! [CFString: Any]
check((first[kCGImagePropertyDPIWidth] as? Double).map { abs($0 - 144) < 1 } ?? false, "Retina DPI is kept")
let again = try ImageFile.export(files[0], box: content, maxWidth: 700, into: out)
let small = ImageFile.load(again)!
check(again.lastPathComponent == "call 1 2.png", "a second export does not overwrite the first")
check(small.width == 700 && small.height == 375, "max width scales in proportion")
check(try files.map { try Data(contentsOf: $0) } == before, "originals are unchanged")

// Replace, with a folder standing in for the Trash
let bin = dir.appendingPathComponent("bin"), rep = dir.appendingPathComponent("replace")
for d in [bin, rep] { try FileManager.default.createDirectory(at: d, withIntermediateDirectories: true) }
let shot = rep.appendingPathComponent("shot.png")
try before[0].write(to: shot)
let old = Date(timeIntervalSince1970: 1_700_000_000)
try FileManager.default.setAttributes([.creationDate: old], ofItemAtPath: shot.path)
func toBin(_ u: URL) throws -> URL? {
    let to = bin.appendingPathComponent(u.lastPathComponent)
    try FileManager.default.moveItem(at: u, to: to)
    return to
}
func names(_ d: URL) -> [String] { (try? FileManager.default.contentsOfDirectory(atPath: d.path).sorted()) ?? [] }

struct Refused: Error {}
check(try (try? ImageFile.replace(shot, box: content, maxWidth: nil, discard: { _ in throw Refused() })) == nil
      && (try Data(contentsOf: shot)) == before[0] && names(rep) == ["shot.png"], "if the Trash refuses, the original stays")
// Another file takes the name right after the original is discarded, so the crop cannot land.
let blocked = try? ImageFile.replace(shot, box: content, maxWidth: nil) { u in
    let to = try toBin(u)
    try Data("in the way".utf8).write(to: u)
    return to
}
check(try blocked == nil && (try Data(contentsOf: bin.appendingPathComponent("shot.png"))) == before[0], "if the crop cannot land, the original is not lost")
try FileManager.default.removeItem(at: shot)
try FileManager.default.moveItem(at: bin.appendingPathComponent("shot.png"), to: shot)

let done = try ImageFile.replace(shot, box: content, maxWidth: nil, discard: toBin)
let now = ImageFile.load(shot)!
check(done == shot && now.width == 1400 && now.height == 750 && allGreen(now), "replace leaves the crop under the same name")
check((try Data(contentsOf: bin.appendingPathComponent("shot.png"))) == before[0], "the original is kept, byte for byte")
check((try FileManager.default.attributesOfItem(atPath: shot.path)[.creationDate] as? Date) == old, "creation date is kept")
check(names(rep) == ["shot.png"], "no temporary files left behind")
for d in [bin, rep] { try FileManager.default.removeItem(at: d) }

if keep { try FileManager.default.removeItem(at: out) } else { try FileManager.default.removeItem(at: dir) }
print(failures == 0 ? "All checks passed" : "\(failures) failed")
exit(failures == 0 ? 0 : 1)
