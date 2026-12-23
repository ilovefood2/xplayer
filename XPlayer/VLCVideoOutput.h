// SPDX-License-Identifier: MIT
#import <AVFoundation/AVFoundation.h>
#import <MobileVLCKit/MobileVLCKit.h>

// Attach before play. Pass nil to stop forwarding frames during asynchronous shutdown.
void XLCSetVideoOutput(VLCMediaPlayer * _Nonnull player, AVSampleBufferVideoRenderer * _Nullable renderer);
