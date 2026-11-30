import SwiftUI

private final class Frames: @unchecked Sendable {
    private let lock = NSLock()
    private let ready = DispatchSemaphore(value: 0)
    private var frames: [PlotFrame] = []

    func publish(_ frame: PlotFrame) {
        lock.lock()
        frames.append(frame)
        lock.unlock()
        ready.signal()
    }

    func next() -> PlotFrame {
        precondition(ready.wait(timeout: .now() + 10) == .success, "FP-RISC frame timed out")
        lock.lock()
        defer { lock.unlock() }
        return frames.removeFirst()
    }
}

@main
struct GrapherSmoke {
    @MainActor static func main() throws {
        let mailbox = Frames()
        let stopped = DispatchSemaphore(value: 0)
        let transport = EmbeddedTransport(onFrame: { (frame: PlotFrame) in mailbox.publish(frame) },
                                          onError: { fatalError($0) })
        Thread.detachNewThread {
            precondition(transport.run(grapher_run) == 0)
            stopped.signal()
        }
        func send(_ event: PlotEvent) throws -> PlotFrame {
            try transport.send(event)
            return mailbox.next()
        }
        let initial = mailbox.next()
        precondition(initial.title == "Parabola" && initial.points.count == 21 && initial.grid)
        let wave = try send(PlotEvent(event: "sample", sample: 1))
        precondition(wave.title == "Triangle wave" && wave.points.count == 21)
        let stars = try send(PlotEvent(event: "sample", sample: 2))
        precondition(stars.title == "Constellation" && stars.points.count == 9 && !stars.connected)
        let clamped = try send(PlotEvent(event: "cursor", x: 200, y: -200))
        precondition(clamped.cursor == PlotPoint(x: 20, y: -10))
        let nudged = try send(PlotEvent(event: "nudge", x: -1, y: 1))
        precondition(nudged.cursor == PlotPoint(x: 19, y: -9))
        let added = try send(PlotEvent(event: "add"))
        precondition(added.points.last == nudged.cursor && added.points.count == 10 && !added.canAdd)
        let duplicate = try send(PlotEvent(event: "add"))
        precondition(duplicate.points == added.points)
        let removed = try send(PlotEvent(event: "remove"))
        precondition(removed.points == stars.points)
        let grid = try send(PlotEvent(event: "grid"))
        let connected = try send(PlotEvent(event: "connect"))
        precondition(!grid.grid && connected.connected)
        let cleared = try send(PlotEvent(event: "clear"))
        precondition(cleared.points.isEmpty)
        let reset = try send(PlotEvent(event: "reset"))
        precondition(reset.points == stars.points && !reset.grid && !reset.connected)

        let geometry = PlotGeometry(size: CGSize(width: 720, height: 400), frame: reset)
        let zero = geometry.location(x: 0, y: 0)
        precondition(abs(geometry.location(x: 1, y: 0).x - zero.x - geometry.unit) < 0.001)
        precondition(abs(zero.y - geometry.location(x: 0, y: 1).y - geometry.unit) < 0.001)
        precondition(geometry.coordinate(at: geometry.location(x: 20, y: -10), frame: reset) ==
                     PlotPoint(x: 20, y: -10))
        precondition(geometry.coordinate(at: .zero, frame: reset) == nil)

        let image = ImageRenderer(content: PlotCanvas(frame: reset, select: { _ in }).frame(width: 720, height: 400))
        precondition(image.cgImage?.width == 720, "The native plot failed to render")
        transport.finish()
        precondition(stopped.wait(timeout: .now() + 10) == .success, "FP-RISC did not stop")
        print("Linked FP-RISC plot state, native coordinate mapping, and rendered canvas: PASS")
    }
}
