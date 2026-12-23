#if canImport(SheetMusicAudioSwiftySynthCore) && canImport(Darwin)
    import Darwin
    import Foundation
    import SheetMusicAudioSwiftySynthCore
    import SwiftySynth
    import Testing

    /// The audio writer thread renders through `HostedSynth` every block; after warm-up that keeps no new memory — the
    /// lock, the playing sequence, the choke hook and the effects bus included.
    ///
    /// Measured on this thread alone (`ThreadHeap`), because the process-global malloc statistics also hold the heap
    /// work of every suite running beside this one. Memory taken and given back within the measurement does not count:
    /// an unoptimized build boxes values it iterates over, tens of thousands of times in a second of rendering.
    struct HostedSynthRealTimeTests {
        @Test func `rendering a playing sequence allocates nothing after warm-up`() throws {
            let synth = try #require(HostedSynth(sampleRate: 48000, voicing: .score))
            #expect(try synth.loadSoundFont(HostedSynthFixtures.clickFont(seconds: 0.2)))
            synth.programSelect(channel: 9, bank: 128, program: 0)
            synth.controlChange(channel: 9, controller: 7, value: 110)
            let smf = try HostedSynthFixtures.smf(
                notes: (0 ..< 4000).map {
                    (tick: $0 * 60, channel: 9, key: $0 % 2 == 0 ? 76 : 77, length: 50)
                },
            )
            let sequence = try #require(synth.attachSequence(smf: smf))
            sequence.play()

            let left = UnsafeMutablePointer<Float>.allocate(capacity: 480)
            let right = UnsafeMutablePointer<Float>.allocate(capacity: 480)
            defer {
                left.deallocate()
                right.deallocate()
            }
            func renderBlocks(_ count: Int) {
                for _ in 0 ..< count {
                    synth.withLock { synth.renderHoldingLock(left: left, right: right, frames: 480) }
                }
            }
            renderBlocks(400)

            // The control: a counter that sees nothing would pass the render below whatever it did.
            var kept: UnsafeMutableRawPointer?
            let control = try ThreadHeap.growth(of: { kept = malloc(64) })
            free(kept)
            #expect(control.blocks == 1 && control.bytes >= 64)

            let rendering = try ThreadHeap.growth(of: { renderBlocks(2000) })
            #expect(rendering.blocks <= 0 && rendering.bytes <= 0, "\(rendering)")
            #expect(sequence.currentTick > 0)
        }
    }

    /// What one thread adds to the heap, through libmalloc's `malloc_logger`: the hook behind malloc stack logging,
    /// called on the acting thread after every allocation and before every free.
    private enum ThreadHeap {
        struct Growth {
            var blocks = 0
            var bytes = 0
        }

        private typealias Logger = @convention(c) (UInt32, UInt, UInt, UInt, UInt, UInt32) -> Void

        // Used inside the hook, which must not allocate: plain values with constant initializers.
        private nonisolated(unsafe) static var thread: UInt = 0
        private nonisolated(unsafe) static var growth = Growth()

        private static func currentThread() -> UInt {
            UInt(bitPattern: pthread_self())
        }

        /// What `body` leaves allocated on the calling thread. One measurement at a time: the hook is process-global.
        static func growth(of body: () -> Void) throws -> Growth {
            let symbol = try #require(dlsym(UnsafeMutableRawPointer(bitPattern: -2), "malloc_logger"))
            let hook = symbol.assumingMemoryBound(to: Logger?.self)
            let previous = hook.pointee
            growth = Growth()
            thread = currentThread()
            hook.pointee = { type, _, second, third, result, _ in
                guard ThreadHeap.currentThread() == ThreadHeap.thread else { return }
                switch type & 6 {
                case 2: // allocation, returning `result`
                    ThreadHeap.growth.blocks += 1
                    ThreadHeap.growth.bytes += malloc_size(UnsafeRawPointer(bitPattern: result))
                case 4: // free of `second`
                    ThreadHeap.growth.blocks -= 1
                    ThreadHeap.growth.bytes -= malloc_size(UnsafeRawPointer(bitPattern: second))
                case 6: // reallocation to `third` bytes; the old size is gone, so all of the new one counts
                    ThreadHeap.growth.bytes += Int(third)
                default:
                    break
                }
            }
            body()
            hook.pointee = previous
            return growth
        }
    }
#endif
