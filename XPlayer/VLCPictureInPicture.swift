// SPDX-License-Identifier: MIT
import AVKit
import SwiftUI

/// The same display layer renders the full player, the mini player, and system PiP.
final class VLCVideoView: UIView {
    override class var layerClass: AnyClass { AVSampleBufferDisplayLayer.self }
    var displayLayer: AVSampleBufferDisplayLayer { layer as! AVSampleBufferDisplayLayer }

    override init(frame: CGRect) {
        super.init(frame: frame)
        var clock: CMTimebase?
        CMTimebaseCreateWithSourceClock(allocator: kCFAllocatorDefault, sourceClock: CMClockGetHostTimeClock(),
                                       timebaseOut: &clock)
        displayLayer.controlTimebase = clock
        displayLayer.videoGravity = .resizeAspect
    }

    required init?(coder: NSCoder) { fatalError("Use init(frame:)") }

    // VLC schedules the frames. Keep the time shown by iOS in sync without
    // rewinding the display clock at every coarse VLC progress notification.
    func synchronize(seconds: Double, rate: Float, seek: Bool = false) {
        guard let clock = displayLayer.controlTimebase else { return }
        if seek || abs(CMTimebaseGetTime(clock).seconds - seconds) > 0.5 {
            CMTimebaseSetTime(clock, time: CMTime(seconds: seconds, preferredTimescale: 600))
        }
        if CMTimebaseGetRate(clock) != Double(rate) {
            CMTimebaseSetRate(clock, rate: Double(rate))
        }
    }
}

extension PlaybackController: @MainActor AVPictureInPictureSampleBufferPlaybackDelegate, @MainActor AVPictureInPictureControllerDelegate {
    func pictureInPictureController(_ controller: AVPictureInPictureController, setPlaying playing: Bool) {
        if playing { resume() } else { pause() }
    }

    func pictureInPictureControllerIsPlaybackPaused(_ controller: AVPictureInPictureController) -> Bool {
        !vlcIsPlaying
    }

    func pictureInPictureControllerTimeRangeForPlayback(_ controller: AVPictureInPictureController) -> CMTimeRange {
        guard vlcPlayer != nil else { return .invalid }
        let duration = vlcDuration > 0 && vlcSeekable
            ? CMTime(seconds: vlcDuration, preferredTimescale: 600) : .positiveInfinity
        return CMTimeRange(start: .zero, duration: duration)
    }

    func pictureInPictureController(_ controller: AVPictureInPictureController, skipByInterval interval: CMTime,
                                    completion: @escaping () -> Void) {
        skip(seconds: interval.seconds)
        completion()
    }

    func pictureInPictureController(_ controller: AVPictureInPictureController,
                                    didTransitionToRenderSize newRenderSize: CMVideoDimensions) {
        // AVKit scales the existing frames to the new window.
    }

    func pictureInPictureControllerWillStartPictureInPicture(_ controller: AVPictureInPictureController) {
        isPictureInPictureActive = true
    }

    func pictureInPictureController(_ controller: AVPictureInPictureController,
                                    failedToStartPictureInPictureWithError error: Error) {
        isPictureInPictureActive = false
    }

    func pictureInPictureControllerDidStopPictureInPicture(_ controller: AVPictureInPictureController) {
        isPictureInPictureActive = false
    }

    func pictureInPictureController(_ controller: AVPictureInPictureController,
                                    restoreUserInterfaceForPictureInPictureStopWithCompletionHandler completion: @escaping (Bool) -> Void) {
        expand()
        completion(isPresented)
    }
}

struct VLCPictureInPictureButton: View {
    let controller: AVPictureInPictureController
    @State private var possible = false

    var body: some View {
        Button("Picture in Picture", systemImage: "pip.enter") {
            controller.startPictureInPicture()
        }
        .labelStyle(.iconOnly)
        .frame(minWidth: 44, minHeight: 44)
        .disabled(!possible)
        .onReceive(controller.publisher(for: \.isPictureInPicturePossible).receive(on: RunLoop.main)) { possible = $0 }
    }
}
