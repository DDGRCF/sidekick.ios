#import "DesktopPeer.h"
#import <WebRTC/WebRTC.h>

@interface DesktopPeer () <RTCPeerConnectionDelegate, RTCDataChannelDelegate, RTCVideoViewDelegate>
@property(nonatomic, strong) RTCMTLVideoView *video;
@property(nonatomic, strong) RTCPeerConnectionFactory *factory;
@property(nonatomic, strong) RTCPeerConnection *peer;
@property(nonatomic, strong) RTCVideoTrack *track;
@property(nonatomic, strong) RTCDataChannel *input;
@property(nonatomic, strong) NSMutableArray<NSString *> *candidates;
@property(nonatomic) BOOL rendered;
@property(nonatomic) BOOL failed;
@property(nonatomic, copy) NSString *answer;
@end

@implementation DesktopPeer
- (instancetype)init {
    if ((self = [super init])) {
        static dispatch_once_t once;
        dispatch_once(&once, ^{ RTCInitializeSSL(); });
        _video = [[RTCMTLVideoView alloc] initWithFrame:CGRectZero];
        _video.videoContentMode = UIViewContentModeScaleAspectFit;
        _video.delegate = self;
        _candidates = [NSMutableArray array];
    }
    return self;
}
- (UIView *)surface { return self.video; }

- (void)negotiate:(NSString *)offer {
    self.factory = [[RTCPeerConnectionFactory alloc]
        initWithEncoderFactory:[[RTCDefaultVideoEncoderFactory alloc] init]
        decoderFactory:[[RTCDefaultVideoDecoderFactory alloc] init]];
    RTCConfiguration *config = [[RTCConfiguration alloc] init];
    config.sdpSemantics = RTCSdpSemanticsUnifiedPlan;
    config.iceServers = @[];
    RTCMediaConstraints *constraints = [[RTCMediaConstraints alloc] initWithMandatoryConstraints:nil optionalConstraints:nil];
    RTCPeerConnection *pc = [self.factory peerConnectionWithConfiguration:config constraints:constraints delegate:self];
    self.peer = pc;
    if (!pc) { self.failed = YES; return; }
    RTCSessionDescription *remote = [[RTCSessionDescription alloc] initWithType:RTCSdpTypeOffer sdp:offer];
    [pc setRemoteDescription:remote completionHandler:^(NSError *error) {
        if (error) { [self fail]; return; }
        [pc answerForConstraints:constraints completionHandler:^(RTCSessionDescription *sdp, NSError *err) {
            if (!sdp || err) { [self fail]; return; }
            [pc setLocalDescription:sdp completionHandler:^(NSError *problem) {
                dispatch_async(dispatch_get_main_queue(), ^{
                    if (self.peer != pc) return;
                    if (problem) self.failed = YES;
                    else self.answer = sdp.sdp;
                });
            }];
        }];
    }];
}
- (void)fail { dispatch_async(dispatch_get_main_queue(), ^{ self.failed = YES; }); }
- (void)accept:(NSString *)candidate {
    RTCIceCandidate *ice = [[RTCIceCandidate alloc] initWithSdp:candidate sdpMLineIndex:0 sdpMid:nil];
    [self.peer addIceCandidate:ice completionHandler:^(NSError *error) { if (error) [self fail]; }];
}
- (NSArray<NSString *> *)drain {
    NSArray *result = [self.candidates copy];
    [self.candidates removeAllObjects];
    return result;
}
- (NSInteger)permissions {
    if (self.input.readyState != RTCDataChannelStateOpen) return 0;
    NSString *label = self.input.label;
    return [label hasPrefix:@"input-"] && label.length == 7 ? [label substringFromIndex:6].integerValue & 7 : 0;
}
- (BOOL)transmit:(NSString *)message {
    if (!self.permissions || self.input.bufferedAmount > 8192) return NO;
    return [self.input sendData:[[RTCDataBuffer alloc] initWithData:[message dataUsingEncoding:NSUTF8StringEncoding] isBinary:NO]];
}
- (void)shutdown {
    self.video.delegate = nil;
    [self.track removeRenderer:self.video];
    self.track = nil;
    self.input.delegate = nil;
    [self.input close];
    self.input = nil;
    self.peer.delegate = nil;
    [self.peer close];
    self.peer = nil;
    self.factory = nil;
}
- (void)peerConnection:(RTCPeerConnection *)pc didGenerateIceCandidate:(RTCIceCandidate *)candidate {
    dispatch_async(dispatch_get_main_queue(), ^{
        if (self.peer == pc && candidate.sdpMLineIndex == 0 && self.candidates.count < 32)
            [self.candidates addObject:candidate.sdp];
    });
}
- (void)peerConnection:(RTCPeerConnection *)pc didAddReceiver:(RTCRtpReceiver *)receiver streams:(NSArray<RTCMediaStream *> *)streams {
    RTCMediaStreamTrack *track = receiver.track;
    if (![track isKindOfClass:RTCVideoTrack.class]) return;
    dispatch_async(dispatch_get_main_queue(), ^{
        if (self.peer != pc || self.track) return;
        self.track = (RTCVideoTrack *)track;
        [self.track addRenderer:self.video];
    });
}
- (void)videoView:(id<RTCVideoRenderer>)view didChangeVideoSize:(CGSize)size {
    dispatch_async(dispatch_get_main_queue(), ^{ self.rendered = size.width > 0 && size.height > 0; });
}
- (void)peerConnection:(RTCPeerConnection *)pc didOpenDataChannel:(RTCDataChannel *)channel {
    dispatch_async(dispatch_get_main_queue(), ^{
        if (self.peer == pc && !self.input && [channel.label hasPrefix:@"input-"]) {
            self.input = channel;
            channel.delegate = self;
        }
    });
}
- (void)peerConnection:(RTCPeerConnection *)pc didChangeIceConnectionState:(RTCIceConnectionState)state {
    if (state == RTCIceConnectionStateFailed || state == RTCIceConnectionStateDisconnected) [self fail];
}
- (void)dataChannelDidChangeState:(RTCDataChannel *)channel {}
- (void)dataChannel:(RTCDataChannel *)channel didReceiveMessageWithBuffer:(RTCDataBuffer *)buffer {}
- (void)peerConnection:(RTCPeerConnection *)pc didChangeSignalingState:(RTCSignalingState)state {}
- (void)peerConnection:(RTCPeerConnection *)pc didAddStream:(RTCMediaStream *)stream {}
- (void)peerConnection:(RTCPeerConnection *)pc didRemoveStream:(RTCMediaStream *)stream {}
- (void)peerConnectionShouldNegotiate:(RTCPeerConnection *)pc {}
- (void)peerConnection:(RTCPeerConnection *)pc didChangeIceGatheringState:(RTCIceGatheringState)state {}
- (void)peerConnection:(RTCPeerConnection *)pc didRemoveIceCandidates:(NSArray<RTCIceCandidate *> *)candidates {}
@end
