import Foundation

// Only the queue and EOF flag are shared. The callbacks and decoder run on
// the FP-RISC worker, and published frames cross to the main actor by value.
final class EmbeddedTransport: @unchecked Sendable {
    private let input = NSCondition()
    private var events: [Data] = []
    private var closed = false
    private let onData: @Sendable (Data) throws -> Void
    private let onError: @Sendable (String) -> Void

    init<Frame: Decodable & Sendable>(onFrame: @escaping @Sendable (Frame) -> Void,
                           onError: @escaping @Sendable (String) -> Void) {
        self.onData = { data in onFrame(try JSONDecoder().decode(Frame.self, from: data)) }
        self.onError = onError
    }

    func send(_ event: some Encodable) throws {
        let data = try JSONEncoder().encode(event)
        input.lock()
        defer { input.unlock() }
        guard !closed else { return }
        events.append(data)
        input.signal()
    }

    func finish() {
        input.lock()
        closed = true
        input.signal()
        input.unlock()
    }

    private func next() -> Data? {
        input.lock()
        defer { input.unlock() }
        while events.isEmpty && !closed { input.wait() }
        return events.isEmpty ? nil : events.removeFirst()
    }

    typealias Read = @convention(c) (UnsafeMutableRawPointer?,
                                      UnsafeMutablePointer<UnsafeMutablePointer<CChar>?>?,
                                      UnsafeMutablePointer<Int>?) -> Int32
    typealias Publish = @convention(c) (UnsafeMutableRawPointer?, UnsafePointer<CChar>?, Int) -> Void

    func run(_ entry: (UnsafeMutableRawPointer, Read, Publish) -> Int32) -> Int32 {
        let context = Unmanaged.passUnretained(self).toOpaque()
        return withExtendedLifetime(self) {
            entry(context, { context, bytes, size in
                let worker = Unmanaged<EmbeddedTransport>.fromOpaque(context!).takeUnretainedValue()
                guard let event = worker.next() else { return 0 }
                guard let allocation = malloc(event.count) else {
                    worker.onError("Could not allocate the FP-RISC event buffer.")
                    worker.finish()
                    return 0
                }
                event.copyBytes(to: UnsafeMutableRawBufferPointer(start: allocation, count: event.count))
                bytes?.pointee = allocation.assumingMemoryBound(to: CChar.self)
                size?.pointee = event.count
                return 1
            }, { context, bytes, size in
                let worker = Unmanaged<EmbeddedTransport>.fromOpaque(context!).takeUnretainedValue()
                do {
                    try worker.onData(Data(bytes: bytes!, count: size))
                } catch {
                    worker.onError("Cannot read the FP-RISC view: \(error.localizedDescription)")
                    worker.finish()
                }
            })
        }
    }
}

struct PlotPoint: Decodable, Equatable, Sendable {
    let x: Int
    let y: Int
}

struct PlotSample: Decodable, Identifiable, Sendable {
    let id: Int
    let name: String
}

// Each frame is an immutable snapshot of the FP-RISC model.
struct PlotFrame: Decodable, Sendable {
    let sample: Int
    let samples: [PlotSample]
    let points: [PlotPoint]
    let cursor: PlotPoint
    let xMin: Int
    let xMax: Int
    let yMin: Int
    let yMax: Int
    let grid: Bool
    let connected: Bool
    let canAdd: Bool
    let notice: String

    var title: String { samples.first { $0.id == sample }?.name ?? "Plot" }
}

struct PlotEvent: Encodable {
    let event: String
    var sample: Int? = nil
    var x: Int? = nil
    var y: Int? = nil
}
