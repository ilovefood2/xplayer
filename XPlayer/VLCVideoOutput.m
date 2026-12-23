// SPDX-License-Identifier: MIT
#import "VLCVideoOutput.h"
#import <MobileVLCKit/vlc/libvlc.h>
#import <MobileVLCKit/vlc/libvlc_renderer_discoverer.h>
#import <MobileVLCKit/vlc/libvlc_picture.h>
#import <MobileVLCKit/vlc/libvlc_media.h>
#import <MobileVLCKit/vlc/libvlc_media_player.h>
#import <objc/runtime.h>

// VLCKit 3.7.3 exposes the underlying libVLC handle in VLCLibVLCBridging.h.
@interface VLCMediaPlayer (XLCBridging)
@property (readonly) void *libVLCMediaPlayer;
@end

@interface XLCVideoOutput : NSObject
@property (nonatomic, strong) AVSampleBufferVideoRenderer *renderer;
@end
@implementation XLCVideoOutput
@end

// libVLC can change resolution or replace the video track during playback.
// Each negotiated format owns its pool until libVLC calls the cleanup callback.
@interface XLCFramePool : NSObject {
@public
    CVPixelBufferPoolRef buffers;
    CVPixelBufferRef discard;
    CMVideoFormatDescriptionRef format;
}
@property (nonatomic, strong) XLCVideoOutput *output;
@end

@implementation XLCFramePool
- (void)dealloc {
    if (format) CFRelease(format);
    CVPixelBufferRelease(discard);
    CVPixelBufferPoolRelease(buffers);
}
@end

static unsigned configureFrames(void **opaque, char *chroma, unsigned *width, unsigned *height,
                                unsigned *pitches, unsigned *lines) {
    @autoreleasepool {
        XLCFramePool *pool = [XLCFramePool new];
        pool.output = (__bridge XLCVideoOutput *)*opaque;
        // AVKit can display these IOSurface-backed YUV frames directly, including in PiP.
        memcpy(chroma, "NV12", 4);
        *width = (*width + 1) & ~1u;
        *height = (*height + 1) & ~1u;
        NSDictionary *attributes = @{
            (id)kCVPixelBufferPixelFormatTypeKey: @(kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange),
            (id)kCVPixelBufferWidthKey: @(*width),
            (id)kCVPixelBufferHeightKey: @(*height),
            (id)kCVPixelBufferBytesPerRowAlignmentKey: @64,
            (id)kCVPixelBufferIOSurfacePropertiesKey: @{}
        };
        if (CVPixelBufferPoolCreate(NULL, NULL, (__bridge CFDictionaryRef)attributes, &pool->buffers) != kCVReturnSuccess ||
            CVPixelBufferPoolCreatePixelBuffer(NULL, pool->buffers, &pool->discard) != kCVReturnSuccess ||
            CMVideoFormatDescriptionCreateForImageBuffer(NULL, pool->discard, &pool->format) != noErr) {
            return 0;
        }
        for (size_t i = 0; i < 2; i++) {
            pitches[i] = (unsigned)CVPixelBufferGetBytesPerRowOfPlane(pool->discard, i);
            lines[i] = (unsigned)CVPixelBufferGetHeightOfPlane(pool->discard, i);
        }
        *opaque = (__bridge_retained void *)pool;
        return 1;
    }
}

static void releaseFrames(void *opaque) {
    CFBridgingRelease(opaque);
}

static void *lockFrame(void *opaque, void **planes) {
    XLCFramePool *pool = (__bridge XLCFramePool *)opaque;
    CVPixelBufferRef frame = NULL;
    // VLC always writes to the returned planes, even if the pool is exhausted.
    if (CVPixelBufferPoolCreatePixelBuffer(NULL, pool->buffers, &frame) != kCVReturnSuccess) {
        frame = CVPixelBufferRetain(pool->discard);
    }
    CVPixelBufferLockBaseAddress(frame, 0);
    planes[0] = CVPixelBufferGetBaseAddressOfPlane(frame, 0);
    planes[1] = CVPixelBufferGetBaseAddressOfPlane(frame, 1);
    return frame;
}

static void unlockFrame(void *opaque, void *picture, void *const *planes) {
    CVPixelBufferUnlockBaseAddress(picture, 0);
}

static void displayFrame(void *opaque, void *picture) {
    @autoreleasepool {
        XLCFramePool *pool = (__bridge XLCFramePool *)opaque;
        XLCVideoOutput *output = pool.output;
        @synchronized (output) {
            AVSampleBufferVideoRenderer *renderer = output.renderer;
            if (renderer.requiresFlushToResumeDecoding || renderer.status == AVQueuedSampleBufferRenderingStatusFailed) {
                [renderer flush];
            }
            if (picture != pool->discard && renderer.readyForMoreMediaData) {
                // VLC already schedules display callbacks against its audio clock.
                CMSampleTimingInfo timing = {kCMTimeInvalid, CMTimebaseGetTime(renderer.timebase), kCMTimeInvalid};
                CMSampleBufferRef sample = NULL;
                if (CMSampleBufferCreateReadyWithImageBuffer(NULL, picture, pool->format, &timing, &sample) == noErr) {
                    [renderer enqueueSampleBuffer:sample];
                    CFRelease(sample);
                }
            }
        }
        CVPixelBufferRelease(picture);
    }
}

void XLCSetVideoOutput(VLCMediaPlayer *player, AVSampleBufferVideoRenderer *renderer) {
    static char outputKey;
    if (!renderer) {
        XLCVideoOutput *output = objc_getAssociatedObject(player, &outputKey);
        @synchronized (output) {
            output.renderer = nil;
        }
        return;
    }
    XLCVideoOutput *output = [XLCVideoOutput new];
    output.renderer = renderer;
    // The player outlives all callbacks, including format changes during stop.
    objc_setAssociatedObject(player, &outputKey, output, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    libvlc_media_player_t *handle = player.libVLCMediaPlayer;
    libvlc_video_set_callbacks(handle, lockFrame, unlockFrame, displayFrame, (__bridge void *)output);
    libvlc_video_set_format_callbacks(handle, configureFrames, releaseFrames);
}
