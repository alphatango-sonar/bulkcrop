import CropCore
import SwiftUI

/// The selected screenshot with the crop box on top. Drag outside the box to draw a new one.
struct CropCanvas: View {
    let image: CGImage
    let box: CropBox
    let onChange: (CropBox) -> Void
    let onEnd: () -> Void

    private enum Mode { case draw, move(CropBox), resize(Handle, CropBox) }
    // Spelled out because `@State` is a macro in recent SDKs and its plugin ships only with full Xcode.
    private let modeState = State<Mode?>(initialValue: nil)
    private var mode: Mode? {
        get { modeState.wrappedValue }
        nonmutating set { modeState.wrappedValue = newValue }
    }

    var body: some View {
        GeometryReader { geo in
            let frame = fitted(in: geo.size)
            let r = rect(box, in: frame)
            ZStack(alignment: .topLeading) {
                Image(decorative: image, scale: 1)
                    .resizable()
                    .interpolation(.high)
                    .frame(width: frame.width, height: frame.height)
                    .offset(x: frame.minX, y: frame.minY)
                Path { p in p.addRect(frame); p.addRect(r) }
                    .fill(.black.opacity(0.55), style: FillStyle(eoFill: true))
                Path(r).stroke(.white, lineWidth: 1.5)
                ForEach(Handle.all, id: \.self) { h in
                    let c = point(h, r)
                    Circle().fill(.white).shadow(radius: 1).frame(width: 10, height: 10).offset(x: c.x - 5, y: c.y - 5)
                }
            }
            .contentShape(Rectangle())
            .gesture(drag(frame, r))
        }
    }

    private func drag(_ frame: CGRect, _ r: CGRect) -> some Gesture {
        DragGesture(minimumDistance: 2)
            .onChanged { g in
                let m = mode ?? start(at: g.startLocation, r)
                mode = m
                let dx = g.translation.width / frame.width, dy = g.translation.height / frame.height
                switch m {
                case .move(let b): onChange(b.moved(dx: dx, dy: dy))
                case .resize(let h, let b): onChange(b.resized(h, dx: dx, dy: dy))
                case .draw:
                    let b = CropBox(from: unit(g.startLocation, frame), to: unit(g.location, frame))
                    if b.isUsable { onChange(b) }
                }
            }
            .onEnded { _ in mode = nil; onEnd() }
    }

    private func start(at p: CGPoint, _ r: CGRect) -> Mode {
        if let h = Handle.all.first(where: { let c = point($0, r); return hypot(c.x - p.x, c.y - p.y) < 14 }) { return .resize(h, box) }
        // A full-image box has no outside to draw in, so dragging inside it draws.
        return r.contains(p) && !box.isFull ? .move(box) : .draw
    }

    private func fitted(in size: CGSize) -> CGRect {
        let pad = 16.0, w = Double(image.width), h = Double(image.height)
        let s = max(min((size.width - 2 * pad) / w, (size.height - 2 * pad) / h), 0.001)
        return CGRect(x: (size.width - w * s) / 2, y: (size.height - h * s) / 2, width: w * s, height: h * s)
    }

    private func rect(_ b: CropBox, in f: CGRect) -> CGRect {
        CGRect(x: f.minX + b.x * f.width, y: f.minY + b.y * f.height, width: b.w * f.width, height: b.h * f.height)
    }

    private func unit(_ p: CGPoint, _ f: CGRect) -> CGPoint {
        CGPoint(x: (p.x - f.minX) / f.width, y: (p.y - f.minY) / f.height)
    }

    private func point(_ h: Handle, _ r: CGRect) -> CGPoint {
        CGPoint(x: h.contains(.left) ? r.minX : h.contains(.right) ? r.maxX : r.midX,
                y: h.contains(.top) ? r.minY : h.contains(.bottom) ? r.maxY : r.midY)
    }
}
