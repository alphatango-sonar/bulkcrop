import CoreGraphics

/// Crop area as fractions (0...1) of the image, origin top-left, so one box fits any image size.
public struct CropBox: Codable, Equatable, Sendable {
    public var x, y, w, h: Double
    public static let full = CropBox(x: 0, y: 0, w: 1, h: 1)
    public static let minSide = 0.01

    public init(x: Double, y: Double, w: Double, h: Double) {
        self.x = x; self.y = y; self.w = w; self.h = h
    }

    /// Box spanning two opposite corners, in any order, clamped to the image.
    public init(from a: CGPoint, to b: CGPoint) {
        func clamp(_ v: Double) -> Double { min(max(v, 0), 1) }
        let l = clamp(min(a.x, b.x)), r = clamp(max(a.x, b.x))
        let t = clamp(min(a.y, b.y)), d = clamp(max(a.y, b.y))
        self.init(x: l, y: t, w: r - l, h: d - t)
    }

    public var isFull: Bool { self == .full }
    public var isUsable: Bool { w >= Self.minSide && h >= Self.minSide }

    /// Whole-pixel rect inside a width x height image, never empty.
    public func pixelRect(width: Int, height: Int) -> CGRect {
        let W = Double(width), H = Double(height)
        let l = min(max((x * W).rounded(), 0), W - 1), t = min(max((y * H).rounded(), 0), H - 1)
        let r = min(max(((x + w) * W).rounded(), l + 1), W), b = min(max(((y + h) * H).rounded(), t + 1), H)
        return CGRect(x: l, y: t, width: r - l, height: b - t)
    }

    /// Same size, shifted, kept inside the image.
    public func moved(dx: Double, dy: Double) -> CropBox {
        var c = self
        c.x = min(max(x + dx, 0), 1 - w)
        c.y = min(max(y + dy, 0), 1 - h)
        return c
    }

    /// Drags the edges in `handle`; the opposite edges stay put.
    public func resized(_ handle: Handle, dx: Double, dy: Double) -> CropBox {
        var l = x, t = y, r = x + w, b = y + h
        let m = Self.minSide
        if handle.contains(.left) { l = min(max(l + dx, 0), r - m) }
        if handle.contains(.right) { r = max(min(r + dx, 1), l + m) }
        if handle.contains(.top) { t = min(max(t + dy, 0), b - m) }
        if handle.contains(.bottom) { b = max(min(b + dy, 1), t + m) }
        return CropBox(x: l, y: t, w: r - l, h: b - t)
    }
}

public struct Handle: OptionSet, Hashable, Sendable {
    public let rawValue: Int
    public init(rawValue: Int) { self.rawValue = rawValue }
    public static let left = Handle(rawValue: 1), right = Handle(rawValue: 2)
    public static let top = Handle(rawValue: 4), bottom = Handle(rawValue: 8)
    /// Corners first, so they win over edges when both are under the pointer.
    public static let all: [Handle] = [
        [.left, .top], [.right, .top], [.left, .bottom], [.right, .bottom],
        .left, .right, .top, .bottom,
    ]
}
