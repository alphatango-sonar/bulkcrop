import AppKit
import CropCore
import SwiftUI

struct Shot: Identifiable {
    let id = UUID()
    let url: URL
    let thumb: CGImage
    let width: Int, height: Int
    /// Set only when this image has its own box instead of the shared one.
    var ownBox: CropBox?
    var sizeKey: String { "\(width)x\(height)" }
}

@MainActor
final class AppState: ObservableObject {
    static let shared = AppState()

    @Published private(set) var shots: [Shot] = []
    @Published var selection: Shot.ID? { didSet { if selection != oldValue { loadSelected() } } }
    @Published private(set) var fullImage: CGImage?
    @Published private(set) var busy = false
    @Published private(set) var status = ""
    @Published private(set) var lastFolder: URL?
    @Published var confirmingReplace = false
    /// nil = a "Cropped" folder next to each original.
    @Published var outputFolder: URL?
    @AppStorage("maxWidth") var maxWidth = 0

    /// One shared box per image size, remembered between launches. Sizes without one follow `latest`.
    @Published private var boxes: [String: CropBox] = [:]
    @Published private var latest: CropBox = .full

    init() {
        let d = UserDefaults.standard
        if let data = d.data(forKey: "boxes"), let v = try? JSONDecoder().decode([String: CropBox].self, from: data) { boxes = v }
        if let data = d.data(forKey: "latest"), let v = try? JSONDecoder().decode(CropBox.self, from: data) { latest = v }
    }

    var selected: Shot? { shots.first { $0.id == selection } }
    var canExport: Bool { !busy && shots.contains { !box(for: $0).isFull } }

    func box(for shot: Shot) -> CropBox { shot.ownBox ?? boxes[shot.sizeKey] ?? latest }

    func setBox(_ box: CropBox) {
        guard let i = shots.firstIndex(where: { $0.id == selection }) else { return }
        if shots[i].ownBox != nil { shots[i].ownBox = box; return }
        boxes[shots[i].sizeKey] = box
        latest = box
    }

    func saveBoxes() {
        UserDefaults.standard.set(try? JSONEncoder().encode(boxes), forKey: "boxes")
        UserDefaults.standard.set(try? JSONEncoder().encode(latest), forKey: "latest")
    }

    func setOwnBox(_ on: Bool) {
        guard let i = shots.firstIndex(where: { $0.id == selection }) else { return }
        shots[i].ownBox = on ? box(for: shots[i]) : nil
    }

    // MARK: Batch

    func add(_ urls: [URL]) {
        Task {
            let found = await Task.detached {
                ImageFile.expand(urls).compactMap { url in
                    ImageFile.preview(url, side: 360).map { Shot(url: url, thumb: $0.image, width: $0.width, height: $0.height) }
                }
            }.value
            var known = Set(shots.map(\.url.standardizedFileURL))
            shots += found.filter { known.insert($0.url.standardizedFileURL).inserted }
            if selection == nil { selection = shots.first?.id }
            status = found.isEmpty ? "No images found there" : ""
        }
    }

    func pickImages() {
        let p = NSOpenPanel()
        p.allowsMultipleSelection = true
        p.canChooseDirectories = true
        p.allowedContentTypes = [.image]
        if p.runModal() == .OK { add(p.urls) }
    }

    func pickOutput() {
        let p = NSOpenPanel()
        p.canChooseFiles = false
        p.canChooseDirectories = true
        p.canCreateDirectories = true
        p.prompt = "Save Here"
        if p.runModal() == .OK { outputFolder = p.url }
    }

    /// Takes the selected image off the list. The file stays where it is.
    func removeSelected() {
        guard !busy, let i = shots.firstIndex(where: { $0.id == selection }) else { return }
        shots.remove(at: i)
        selection = shots.isEmpty ? nil : shots[min(i, shots.count - 1)].id
    }

    func clear() {
        shots = []
        selection = nil
        status = ""
        lastFolder = nil
    }

    private func loadSelected() {
        fullImage = nil
        guard let shot = selected else { return }
        Task {
            let img = await Task.detached { ImageFile.load(shot.url) }.value
            if selection == shot.id { fullImage = img }
        }
    }

    // MARK: Output

    func copySelected() {
        guard let shot = selected, let img = fullImage,
              let cut = try? ImageFile.crop(img, to: box(for: shot), maxWidth: maxWidth > 0 ? maxWidth : nil) else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.writeObjects([NSImage(cgImage: cut, size: .zero)])
        status = "Copied \(cut.width) × \(cut.height)"
    }

    func export() {
        guard canExport else { return }
        let chosen = outputFolder
        run(shots, done: "saved") { url, box, limit in
            let folder = chosen ?? url.deletingLastPathComponent().appendingPathComponent("Cropped")
            try ImageFile.export(url, box: box, maxWidth: limit, into: folder)
            return folder
        }
    }

    /// Replaces the originals, which go to the Trash. Done images leave the list so they cannot be cropped twice.
    func replaceOriginals() {
        guard canExport else { return }
        run(toReplace, done: "replaced, originals in the Trash", removeDone: true) { url, box, limit in
            try ImageFile.replace(url, box: box, maxWidth: limit).deletingLastPathComponent()
        }
    }

    /// Images whose box covers everything have nothing to crop, so replacing skips them.
    var toReplace: [Shot] { shots.filter { !box(for: $0).isFull } }

    /// Runs `work` on each image off the main thread. `work` returns the folder it wrote to.
    private func run(_ batch: [Shot], done: String, removeDone: Bool = false,
                     work: @escaping @Sendable (URL, CropBox, Int?) throws -> URL) {
        saveBoxes()
        busy = true
        lastFolder = nil
        let jobs = batch.map { (id: $0.id, url: $0.url, box: box(for: $0)) }
        let limit = maxWidth > 0 ? maxWidth : nil
        Task {
            var finished = Set<Shot.ID>(), failed: [String] = []
            for (n, job) in jobs.enumerated() {
                status = "Cropping \(n + 1) of \(jobs.count)…"
                do {
                    lastFolder = try await Task.detached { try work(job.url, job.box, limit) }.value
                    finished.insert(job.id)
                } catch {
                    failed.append("\(job.url.lastPathComponent) \(error.localizedDescription)")
                }
            }
            if removeDone {
                shots.removeAll { finished.contains($0.id) }
                if selected == nil { selection = shots.first?.id }
            }
            status = "\(finished.count) \(done)" + (failed.isEmpty ? "" : ". \(failed.count) failed: " + failed.joined(separator: "; "))
            busy = false
        }
    }
}
