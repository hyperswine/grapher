import AppKit
import SwiftUI

@MainActor
final class GrapherHost: ObservableObject {
    @Published private(set) var frame: PlotFrame?
    @Published private(set) var failure: String?
    @Published var confirmingClear = false
    private var transport: EmbeddedTransport?

    func start() {
        guard transport == nil, failure == nil else { return }
        let worker = EmbeddedTransport(onFrame: { [weak self] (frame: PlotFrame) in
            DispatchQueue.main.async { self?.frame = frame }
        }, onError: { [weak self] message in
            DispatchQueue.main.async { self?.failure = message }
        })
        transport = worker
        Thread.detachNewThread { [weak self] in
            let status = worker.run(grapher_run)
            DispatchQueue.main.async {
                self?.transport = nil
                if status != 0 && self?.failure == nil {
                    self?.failure = "The plot engine exited with status \(status)."
                }
            }
        }
    }

    func stop() { transport?.finish() }

    func send(_ event: PlotEvent) {
        guard failure == nil else { return }
        do { try transport?.send(event) }
        catch { failure = error.localizedDescription }
    }

    func command(_ name: String) { send(PlotEvent(event: name)) }
}

struct PlotGeometry {
    let rect: CGRect
    let unit: CGFloat
    let xMin: Int
    let yMax: Int

    init(size: CGSize, frame: PlotFrame) {
        xMin = frame.xMin
        yMax = frame.yMax
        let dx = CGFloat(frame.xMax - frame.xMin)
        let dy = CGFloat(frame.yMax - frame.yMin)
        unit = max(0, min((size.width - 84) / dx, (size.height - 74) / dy))
        let width = dx * unit
        let height = dy * unit
        rect = CGRect(x: (size.width - width) / 2 + 7, y: (size.height - height) / 2 - 3,
                      width: width, height: height)
    }

    func location(x: Int, y: Int) -> CGPoint {
        CGPoint(x: rect.minX + CGFloat(x - xMin) * unit,
                y: rect.minY + CGFloat(yMax - y) * unit)
    }

    func coordinate(at point: CGPoint, frame: PlotFrame) -> PlotPoint? {
        guard unit > 0, rect.insetBy(dx: -unit / 2, dy: -unit / 2).contains(point) else { return nil }
        let x = xMin + Int(((point.x - rect.minX) / unit).rounded())
        let y = yMax - Int(((point.y - rect.minY) / unit).rounded())
        return PlotPoint(x: min(frame.xMax, max(frame.xMin, x)),
                         y: min(frame.yMax, max(frame.yMin, y)))
    }
}

struct PlotCanvas: View {
    let frame: PlotFrame
    let select: (PlotPoint) -> Void

    var body: some View {
        GeometryReader { proxy in
            let grid = PlotGeometry(size: proxy.size, frame: frame)
            Canvas { context, _ in
                draw(context, grid)
            }
            .contentShape(Rectangle())
            .gesture(SpatialTapGesture().onEnded {
                if let point = grid.coordinate(at: $0.location, frame: frame) { select(point) }
            })
            .accessibilityLabel("Coordinate plot")
            .accessibilityValue("\(frame.points.count) points, cursor \(frame.cursor.x), \(frame.cursor.y)")
            .accessibilityHint("Use the coordinate inspector to select a point from the keyboard.")
        }
        .background(Color(nsColor: .textBackgroundColor), in: RoundedRectangle(cornerRadius: 13))
        .overlay {
            RoundedRectangle(cornerRadius: 13).strokeBorder(Color(nsColor: .separatorColor).opacity(0.45))
        }
    }

    private func draw(_ context: GraphicsContext, _ grid: PlotGeometry) {
        guard grid.unit > 0 else { return }
        let rect = grid.rect
        let origin = grid.location(x: 0, y: 0)
        let boundary = Color(nsColor: .separatorColor)
        let accent = Color.accentColor
        var minor = Path()
        var major = Path()
        if frame.grid {
            for x in frame.xMin...frame.xMax {
                let px = grid.location(x: x, y: 0).x
                let segment = [CGPoint(x: px, y: rect.minY), CGPoint(x: px, y: rect.maxY)]
                if x.isMultiple(of: 5) { major.addLines(segment) } else { minor.addLines(segment) }
            }
            for y in frame.yMin...frame.yMax {
                let py = grid.location(x: 0, y: y).y
                let segment = [CGPoint(x: rect.minX, y: py), CGPoint(x: rect.maxX, y: py)]
                if y.isMultiple(of: 5) { major.addLines(segment) } else { minor.addLines(segment) }
            }
            context.stroke(minor, with: .color(boundary.opacity(0.22)), lineWidth: 0.5)
            context.stroke(major, with: .color(boundary.opacity(0.55)), lineWidth: 0.8)
        }
        var axes = Path(rect)
        axes.addLines([CGPoint(x: origin.x, y: rect.minY), CGPoint(x: origin.x, y: rect.maxY)])
        axes.addLines([CGPoint(x: rect.minX, y: origin.y), CGPoint(x: rect.maxX, y: origin.y)])
        context.stroke(axes, with: .color(Color.secondary.opacity(0.62)), lineWidth: 0.8)

        for x in frame.xMin...frame.xMax where x.isMultiple(of: 5) {
            let px = grid.location(x: x, y: 0).x
            context.draw(tick("\(x)"), at: CGPoint(x: px, y: rect.maxY + 10), anchor: .top)
        }
        for y in frame.yMin...frame.yMax where y.isMultiple(of: 5) {
            let py = grid.location(x: 0, y: y).y
            context.draw(tick("\(y)"), at: CGPoint(x: rect.minX - 9, y: py), anchor: .trailing)
        }
        context.draw(tick("x"), at: CGPoint(x: rect.maxX + 12, y: origin.y), anchor: .leading)
        context.draw(tick("y"), at: CGPoint(x: origin.x, y: rect.minY - 8), anchor: .bottom)

        if frame.connected && frame.points.count > 1 {
            var line = Path()
            line.addLines(frame.points.map { grid.location(x: $0.x, y: $0.y) })
            context.stroke(line, with: .color(accent.opacity(0.70)), style: StrokeStyle(lineWidth: 1.5, lineJoin: .round))
        }
        for point in frame.points {
            let p = grid.location(x: point.x, y: point.y)
            context.fill(Path(ellipseIn: CGRect(x: p.x - 3.4, y: p.y - 3.4, width: 6.8, height: 6.8)),
                         with: .color(accent))
        }
        let cursor = grid.location(x: frame.cursor.x, y: frame.cursor.y)
        let ring = Path(ellipseIn: CGRect(x: cursor.x - 7, y: cursor.y - 7, width: 14, height: 14))
        context.stroke(ring, with: .color(.orange), lineWidth: 2)
    }

    private func tick(_ label: String) -> Text {
        Text(label).font(.system(size: 10, design: .monospaced)).foregroundColor(.secondary)
    }
}

struct GrapherWindow: View {
    let frame: PlotFrame
    let send: (PlotEvent) -> Void
    @Binding var confirmingClear: Bool

    var body: some View {
        NavigationSplitView {
            List(selection: Binding<Int?>(
                get: { frame.sample },
                set: { if let sample = $0, sample != frame.sample { send(PlotEvent(event: "sample", sample: sample)) } }
            )) {
                Section("Samples") {
                    ForEach(frame.samples) { sample in
                        Label(sample.name, systemImage: symbol(for: sample.id)).tag(sample.id)
                    }
                }
            }
            .listStyle(.sidebar)
            .navigationSplitViewColumnWidth(min: 160, ideal: 180, max: 240)
        } detail: {
            HStack(spacing: 0) {
                VStack(alignment: .leading, spacing: 15) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(frame.title).font(.title2.weight(.semibold))
                        Text("\(frame.points.count) \(frame.points.count == 1 ? "point" : "points")")
                            .foregroundStyle(.secondary)
                            .monospacedDigit()
                    }
                    PlotCanvas(frame: frame) { point in
                        send(PlotEvent(event: "cursor", x: point.x, y: point.y))
                    }
                    Text(frame.notice.isEmpty ? "Click the plot to select a coordinate." : frame.notice)
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                .padding(20)
                Divider()
                inspector
            }
            .navigationTitle("FP-RISC Grapher")
            .toolbar {
                ToolbarItemGroup {
                    toolbarToggle("Grid", icon: "grid", active: frame.grid, event: "grid", shortcut: "g")
                    toolbarToggle("Connect Points", icon: "point.topleft.down.to.point.bottomright.curvepath",
                                  active: frame.connected, event: "connect", shortcut: "l")
                    Button { command("reset") } label: { Label("Reset Sample", systemImage: "arrow.counterclockwise") }
                        .help("Restore the original sample")
                    Button { confirmingClear = true } label: { Label("Clear Points", systemImage: "trash") }
                        .disabled(frame.points.isEmpty)
                }
            }
            .confirmationDialog("Clear all points?", isPresented: $confirmingClear, titleVisibility: .visible) {
                Button("Clear Points", role: .destructive) { command("clear") }
            } message: {
                Text("You can restore the original sample with Reset Sample.")
            }
        }
    }

    private var inspector: some View {
        VStack(alignment: .leading, spacing: 15) {
            Text("Point Inspector").font(.headline)
            VStack(spacing: 10) {
                coordinate("X", value: frame.cursor.x, range: frame.xMin...frame.xMax, horizontal: true)
                coordinate("Y", value: frame.cursor.y, range: frame.yMin...frame.yMax, horizontal: false)
            }
            Button { command("add") } label: {
                Label("Add Point", systemImage: "plus")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .disabled(!frame.canAdd)
            .keyboardShortcut(.defaultAction)
            Button { command("remove") } label: { Label("Remove Last", systemImage: "minus.circle") }
                .disabled(frame.points.isEmpty)
            if !frame.canAdd {
                Text("A point exists here.").font(.callout).foregroundStyle(.secondary)
            }
            Spacer()
        }
        .padding(16)
        .frame(width: 176, alignment: .topLeading)
        .background(Color(nsColor: .controlBackgroundColor))
    }

    private func coordinate(_ axis: String, value: Int, range: ClosedRange<Int>, horizontal: Bool) -> some View {
        Stepper(
            "\(axis): \(value)",
            onIncrement: { if value < range.upperBound { nudge(horizontal, by: 1) } },
            onDecrement: { if value > range.lowerBound { nudge(horizontal, by: -1) } }
        )
        .monospacedDigit()
    }

    private func nudge(_ horizontal: Bool, by delta: Int) {
        send(PlotEvent(event: "nudge", x: horizontal ? delta : 0, y: horizontal ? 0 : delta))
    }

    private func toolbarToggle(_ title: String, icon: String, active: Bool, event: String, shortcut: KeyEquivalent) -> some View {
        Toggle(isOn: Binding(get: { active }, set: { if $0 != active { command(event) } })) {
            Label(title, systemImage: icon)
        }
        .toggleStyle(.button)
        .keyboardShortcut(shortcut, modifiers: .command)
        .help(title)
    }

    private func command(_ event: String) { send(PlotEvent(event: event)) }

    private func symbol(for sample: Int) -> String {
        switch sample {
        case 0: "chart.line.uptrend.xyaxis"
        case 1: "waveform.path"
        default: "sparkles"
        }
    }
}

final class GrapherLifecycle: NSObject, NSApplicationDelegate {
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
}

#if !GRAPHER_SMOKE
@main
struct NativeGrapher: App {
    @NSApplicationDelegateAdaptor(GrapherLifecycle.self) private var lifecycle
    @StateObject private var host = GrapherHost()

    var body: some Scene {
        Window("FP-RISC Grapher", id: "grapher") {
            Group {
                if let failure = host.failure {
                    Label(failure, systemImage: "exclamationmark.triangle").padding()
                } else if let frame = host.frame {
                    GrapherWindow(frame: frame, send: host.send, confirmingClear: $host.confirmingClear)
                } else {
                    ProgressView("Opening plot…").padding()
                }
            }
            .frame(minWidth: 840, minHeight: 520)
            .task { host.start() }
            .onDisappear { host.stop() }
        }
        .defaultSize(width: 1120, height: 690)
    }
}
#endif
