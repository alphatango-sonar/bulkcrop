import CropCore
import SwiftUI

struct ContentView: View {
    @ObservedObject var state: AppState

    var body: some View {
        Group {
            if state.shots.isEmpty { empty } else { editor }
        }
        .frame(minWidth: 1000, minHeight: 520)
        .confirmationDialog("Replace \(state.toReplace.count) original\(state.toReplace.count == 1 ? "" : "s") with the cropped version?",
                            isPresented: $state.confirmingReplace) {
            Button("Crop & Replace") { state.replaceOriginals() }
        } message: {
            Text("The originals go to the Trash, so you can still get them back.")
        }
        .dropDestination(for: URL.self) { urls, _ in state.add(urls); return true }
    }

    private var empty: some View {
        ContentUnavailableView {
            Label("Drop your screenshots here", systemImage: "crop")
        } description: {
            Text(state.status.isEmpty ? "Files or a whole folder. Draw one box and it applies to all of them." : state.status)
        } actions: {
            Button("Choose Images…") { state.pickImages() }
            if let folder = state.lastFolder {
                Button("Show in Finder") { NSWorkspace.shared.open(folder) }.buttonStyle(.link)
            }
        }
    }

    private var editor: some View {
        HSplitView {
            List(state.shots, selection: $state.selection) { shot in
                ShotRow(shot: shot, box: state.box(for: shot))
            }
            .frame(minWidth: 180, idealWidth: 210, maxWidth: 240)
            .onDeleteCommand { state.removeSelected() }

            VStack(spacing: 0) {
                if let shot = state.selected {
                    // The thumbnail stands in while the full image loads, so switching does not flicker.
                    CropCanvas(image: state.fullImage ?? shot.thumb, box: state.box(for: shot), onChange: state.setBox, onEnd: state.saveBoxes)
                    Divider()
                    options(shot)
                } else {
                    Spacer().frame(maxWidth: .infinity)
                }
                Divider()
                footer
            }
            .frame(minWidth: 740)
        }
    }

    private func options(_ shot: Shot) -> some View {
        let r = state.box(for: shot).pixelRect(width: shot.width, height: shot.height)
        return HStack(spacing: 14) {
            Text(verbatim: "\(shot.width) × \(shot.height)  →  \(Int(r.width)) × \(Int(r.height))").monospacedDigit().foregroundStyle(.secondary)
            Spacer()
            Toggle("Different box for this image", isOn: Binding(get: { shot.ownBox != nil }, set: state.setOwnBox))
            Button("Reset Box") { state.setBox(.full); state.saveBoxes() }
            Button("Copy This One") { state.copySelected() }
        }
        .padding(.horizontal, 14).padding(.vertical, 9)
    }

    private var footer: some View {
        HStack(spacing: 14) {
            Button("Add…") { state.pickImages() }
            Button("Clear") { state.clear() }
            Text(state.status).foregroundStyle(.secondary).lineLimit(2).help(state.status)
            if let folder = state.lastFolder, !state.busy {
                Button("Show in Finder") { NSWorkspace.shared.open(folder) }.buttonStyle(.link)
            }
            Spacer()
            Menu("Save to: \(state.outputFolder?.lastPathComponent ?? "Cropped")") {
                Button("Cropped, next to originals") { state.outputFolder = nil }
                Button("Choose Folder…") { state.pickOutput() }
            }
            .fixedSize()
            Picker("Width", selection: state.$maxWidth) {
                Text("Original").tag(0)
                ForEach([2560, 1920, 1280], id: \.self) { Text("Max \(String($0)) px").tag($0) }
            }
            .fixedSize()
            Button("Crop & Replace…") { state.confirmingReplace = true }
                .disabled(!state.canExport)
                .help("Swap the originals for their crops. The originals go to the Trash.")
            Button("Crop \(state.shots.count)") { state.export() }
                .buttonStyle(.borderedProminent)
                .disabled(!state.canExport)
                .help("Save copies. The originals stay as they are.")
        }
        .disabled(state.busy)
        .padding(.horizontal, 14).padding(.vertical, 10)
    }
}

/// Thumbnail with the box drawn on it, so a wrong crop is visible without opening each image.
private struct ShotRow: View {
    let shot: Shot
    let box: CropBox

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Image(decorative: shot.thumb, scale: 1)
                .resizable()
                .aspectRatio(contentMode: .fit)
                .overlay {
                    GeometryReader { g in
                        let r = CGRect(x: box.x * g.size.width, y: box.y * g.size.height,
                                       width: box.w * g.size.width, height: box.h * g.size.height)
                        Path { p in p.addRect(CGRect(origin: .zero, size: g.size)); p.addRect(r) }
                            .fill(.black.opacity(0.6), style: FillStyle(eoFill: true))
                        Path(r).stroke(shot.ownBox == nil ? Color.white : Color.orange, lineWidth: 1)
                    }
                }
            Text(shot.url.lastPathComponent).font(.caption).lineLimit(1).truncationMode(.middle)
        }
        .padding(.vertical, 4)
    }
}
