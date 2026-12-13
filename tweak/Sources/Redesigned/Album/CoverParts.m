// Album redesign: the cover page's parts (CoverParts.h).
#import "CoverParts.h"
#import <AVFoundation/AVFoundation.h>
#import "Core/SGCore.h"
#import "Redesigned/Kit/SGRKit.h"
#import "Settings/SGPageStyle.h"

#pragma mark - SGRAlbumFootDate

@implementation SGRAlbumFootDate
@end

#pragma mark - SGRCommunityReport

@implementation SGRCommunityReport

- (UIContextMenuConfiguration *)contextMenuInteraction:(UIContextMenuInteraction *)interaction
                        configurationForMenuAtLocation:(CGPoint)location {
    __weak SGRCommunityReport *weakSelf = self;
    return [UIContextMenuConfiguration configurationWithIdentifier:self.coverID previewProvider:nil
                                                    actionProvider:^UIMenu *(NSArray<UIMenuElement *> *suggested) {
        SGRCommunityReport *owner = weakSelf;
        UIAction *report = [UIAction actionWithTitle:@"Report This Cover"
                                              image:[UIImage systemImageNamed:@"flag"]
                                         identifier:nil
                                            handler:^(UIAction *action) {
            [owner report];
        }];
        report.attributes = UIMenuElementAttributesDestructive;
        return [UIMenu menuWithTitle:owner.coverID ?: @"" children:@[report]];
    }];
}

// Spour has no cover service to send to, so the id is kept where a person can paste it into a report.
- (void)report {
    if (!self.coverID.length) return;
    UIPasteboard.generalPasteboard.string = self.coverID;
    SGLog(@"redesign album: reported cover %@ (id copied)", self.coverID);
}

@end

#pragma mark - SGRCoverClipView

@implementation SGRCoverClipView {
    AVQueuePlayer *_player;
    AVPlayerLooper *_looper;
}

+ (Class)layerClass {
    return AVPlayerLayer.class;
}

- (instancetype)initWithFile:(NSURL *)file {
    if (!(self = [super initWithFrame:CGRectZero])) return nil;
    AVQueuePlayer *player = [AVQueuePlayer new];
    player.muted = YES;
    player.allowsExternalPlayback = NO;
    player.preventsDisplaySleepDuringVideoPlayback = NO;
    _looper = [AVPlayerLooper playerLooperWithPlayer:player templateItem:[AVPlayerItem playerItemWithURL:file]];
    _player = player;
    AVPlayerLayer *layer = (AVPlayerLayer *)self.layer;
    layer.player = player;
    layer.videoGravity = AVLayerVideoGravityResizeAspectFill;
    return self;
}

- (void)didMoveToWindow {
    [super didMoveToWindow];
    BOOL front = UIApplication.sharedApplication.applicationState == UIApplicationStateActive;
    if (self.window && front) [_player play];
    else [_player pause];
}

@end

#pragma mark - SGRCoverEditorPlayerView

@implementation SGRCoverEditorPlayerView

+ (Class)layerClass {
    return AVPlayerLayer.class;
}

@end

#pragma mark - SGRCoverHold

@implementation SGRCoverHold

- (BOOL)gestureRecognizerShouldBegin:(UIGestureRecognizer *)recognizer {
    return _inArea ? _inArea(recognizer) : YES;
}

// Attached as the long press's target: a long press sends its action with Began when it has been held.
- (void)fire:(UIGestureRecognizer *)recognizer {
    if (recognizer.state != UIGestureRecognizerStateBegan) return;
    if (_held) _held(recognizer);
}

@end

#pragma mark - SGRCoverShareLine

@implementation SGRCoverShareLine {
    SGRCoverItem *_item;
    NSString *_kind;
    NSString *_spotifyID;
    NSString *_fileID;
    UILabel *_title;
    UILabel *_detail;
    UIButton *_shareButton;
}

- (instancetype)initWithItem:(SGRCoverItem *)item kind:(NSString *)kind spotifyID:(NSString *)spotifyID fileID:(NSString *)fileID {
    if (!(self = [super initWithFrame:CGRectZero])) return nil;
    _item = item;
    _kind = [kind copy];
    _spotifyID = [spotifyID copy];
    _fileID = [fileID copy];
    self.axis = UILayoutConstraintAxisHorizontal;
    self.alignment = UIStackViewAlignmentCenter;
    self.spacing = 8;

    _title = [[UILabel alloc] initWithFrame:CGRectZero];
    _title.font = [UIFont systemFontOfSize:15 weight:UIFontWeightMedium];
    _title.textColor = SGRPrimary();
    _detail = [[UILabel alloc] initWithFrame:CGRectZero];
    _detail.font = [UIFont systemFontOfSize:13];
    _detail.textColor = SGRSecondary();
    _shareButton = [UIButton buttonWithType:UIButtonTypeSystem];
    [_shareButton setImage:[UIImage systemImageNamed:@"square.and.arrow.up"] forState:UIControlStateNormal];
    [_shareButton addTarget:self action:@selector(share) forControlEvents:UIControlEventTouchUpInside];
    for (UIView *view in @[_title, _detail, _shareButton]) [self addArrangedSubview:view];
    [self refresh];
    return self;
}

- (void)dealloc {
    // Nothing is observed and nothing is scheduled: the labels go with the stack.
}

- (void)refresh {
    _title.text = _item.title.length ? _item.title : _spotifyID;
    _detail.text = _kind.length ? [_kind capitalizedString] : (_fileID.length ? @"Your own" : nil);
    [self setNeedsLayout];
}

- (void)share {
    NSMutableArray *items = [NSMutableArray array];
    if (_item.title.length) [items addObject:_item.title];
    if (_item.artist.length) [items addObject:_item.artist];
    if (_spotifyID.length) [items addObject:_spotifyID];
    if (!items.count) return;
    UIActivityViewController *share = [[UIActivityViewController alloc] initWithActivityItems:items applicationActivities:nil];
    UIViewController *top = SGTopController();
    if (!top) return;
    if (share.popoverPresentationController) {
        share.popoverPresentationController.sourceView = self;
        share.popoverPresentationController.sourceRect = self.bounds;
    }
    [top presentViewController:share animated:YES completion:nil];
}

@end

#pragma mark - SGRCoverThumbLook

@implementation SGRCoverThumbLook
@end
