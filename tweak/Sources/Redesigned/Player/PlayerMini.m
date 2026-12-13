#import <objc/message.h>
#import "Core/SGCore.h"
#import "Redesigned/Kit/SGRKit.h"
#import "Shared/Player/PlayerState.h"
#import "Shared/Player/SGQueueWatch.h"
#import "PlayerMini.h"
#import "PlayerPull.h"
#import "PlayerStage.h"
#import "PlayerMix.h"

static const CGFloat kArtSide = 36;
static const CGFloat kButton = 40;

// The queue changed: the peek card's next song may no longer be the next song.
static NSString *const kMiniQueueChanged = @"spotifyglass.redesign.player.miniQueueDidChange";

BOOL SGRMiniPlayerEnabled(void) {
    return SGHidden(SGRKeyMiniPlayer);
}

BOOL SGRDragOpenEnabled(void) {
    return SGEnabled(SGRKeyDragOpen);
}

#pragma mark - the marquee

@implementation SGRMarqueeLabel {
    UIView *_scroll;
    UILabel *_first, *_second;
    CGFloat _textWidth;
}

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (!self) return nil;
    self.clipsToBounds = YES;
    self.userInteractionEnabled = NO;
    _gap = 32;
    _speed = 24;
    _scroll = [UIView new];
    _scroll.userInteractionEnabled = NO;
    [self addSubview:_scroll];
    _first = [UILabel new];
    _second = [UILabel new];
    for (UILabel *label in @[_first, _second]) {
        label.numberOfLines = 1;
        [_scroll addSubview:label];
    }
    _second.hidden = YES;
    return self;
}

- (void)setText:(NSString *)text {
    _text = [text copy];
    _first.text = text;
    _second.text = text;
    [self setNeedsLayout];
}

- (void)setFont:(UIFont *)font {
    _font = font;
    _first.font = font;
    _second.font = font;
    [self setNeedsLayout];
}

- (void)setTextColor:(UIColor *)textColor {
    _textColor = textColor;
    _first.textColor = textColor;
    _second.textColor = textColor;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat height = CGRectGetHeight(self.bounds), width = CGRectGetWidth(self.bounds);
    _textWidth = ceil([_first sizeThatFits:CGSizeMake(CGFLOAT_MAX, height)].width);
    _first.frame = CGRectMake(0, 0, _textWidth, height);
    _second.frame = CGRectMake(_textWidth + _gap, 0, _textWidth, height);
    BOOL scrolls = width > 0 && _textWidth > width;
    _second.hidden = !scrolls;
    [_scroll.layer removeAnimationForKey:@"marquee"];
    if (!scrolls || !self.window || SGRReduceMotion()) return;
    CGFloat distance = _textWidth + _gap;
    CABasicAnimation *move = [CABasicAnimation animationWithKeyPath:@"transform.translation.x"];
    move.fromValue = @0;
    move.toValue = @(-distance);
    move.duration = distance / MAX(1, _speed);
    move.repeatCount = HUGE_VALF;
    move.timingFunction = [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionLinear];
    [_scroll.layer addAnimation:move forKey:@"marquee"];
}

- (void)didMoveToWindow {
    [super didMoveToWindow];
    [self setNeedsLayout];
}

@end

#pragma mark - the mini player

@interface SGRMiniPlayer () <SGPlayerStateObserver, UIGestureRecognizerDelegate>
@end

@implementation SGRMiniPlayer {
    UIView *_content;
    UIImageView *_artwork;
    SGRMarqueeLabel *_title;
    UILabel *_artist;
    SGRGlyphButton *_play, *_shuffleButton, *_previousButton, *_nextButton, *_repeatButton;
    SGRGlyphButton *_lyricsButton, *_queueButton, *_likeButton;
    NSArray<SGRGlyphButton *> *_transport;
    SGRMiniControl _controls;
    UIPanGestureRecognizer *_pan;
    UITapGestureRecognizer *_tap;
    BOOL _shuffleOn;
    NSInteger _repeatCount;
    BOOL _artistMinimized, _squareArtwork;
    NSInteger _artists;
    BOOL _swiping, _watchingArtwork, _liked;
    UIView *_peek;
    SPTPlayerTrack *_peekTrack;
    BOOL _peekAsked, _landing;
    NSString *_expectedURI;
    SGQueueWatch *_queueWatch;
}

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (!self) return nil;
    self.backgroundColor = UIColor.clearColor;
    self.clipsToBounds = NO;

    _content = [UIView new];
    _content.clipsToBounds = YES;
    _content.layer.cornerCurve = kCACornerCurveContinuous;
    [self addSubview:_content];

    _artwork = [[UIImageView alloc] initWithFrame:CGRectZero];
    _artwork.contentMode = UIViewContentModeScaleAspectFill;
    _artwork.clipsToBounds = YES;
    _artwork.userInteractionEnabled = NO;
    [_content addSubview:_artwork];

    _title = [SGRMarqueeLabel new];
    _title.textColor = SGRPrimary();
    _title.font = SGRFont(UIFontTextStyleSubheadline, UIFontWeightSemibold, UIContentSizeCategoryExtraExtraLarge);
    [_content addSubview:_title];

    _artist = [UILabel new];
    _artist.textColor = SGRSecondary();
    _artist.font = SGRFont(UIFontTextStyleCaption1, UIFontWeightRegular, UIContentSizeCategoryExtraLarge);
    _artist.lineBreakMode = NSLineBreakByTruncatingTail;
    _artist.userInteractionEnabled = NO;
    [_content addSubview:_artist];

    __weak SGRMiniPlayer *weakSelf = self;
    _previousButton = [SGRGlyphButton buttonWithSymbol:@"backward.fill" pointSize:17 title:@"Previous"];
    _previousButton.onTap = ^{ [weakSelf skip:NO]; };
    _play = [SGRGlyphButton buttonWithSymbol:@"play.fill" pointSize:20 title:@"Play"];
    _play.onTap = ^{ [weakSelf togglePlay]; };
    _nextButton = [SGRGlyphButton buttonWithSymbol:@"forward.fill" pointSize:17 title:@"Next"];
    _nextButton.onTap = ^{ [weakSelf skip:YES]; };
    _shuffleButton = [SGRGlyphButton buttonWithSymbol:@"shuffle" pointSize:15 title:@"Shuffle"];
    _shuffleButton.onTap = ^{ [weakSelf pressShuffle]; };
    _repeatButton = [SGRGlyphButton buttonWithSymbol:@"repeat" pointSize:15 title:@"Repeat"];
    _repeatButton.onTap = ^{ [weakSelf pressRepeat]; };
    _lyricsButton = [SGRGlyphButton buttonWithSymbol:@"quote.bubble" pointSize:15 title:@"Lyrics"];
    _lyricsButton.onTap = ^{ [weakSelf pressLyrics]; };
    _queueButton = [SGRGlyphButton buttonWithSymbol:@"list.bullet" pointSize:15 title:@"Queue"];
    _queueButton.onTap = ^{ [weakSelf pressQueue]; };
    _likeButton = [SGRGlyphButton buttonWithSymbol:@"heart" pointSize:15 title:@"Like"];
    _likeButton.onTap = ^{ [weakSelf pressLike]; };
    _transport = @[_previousButton, _play, _nextButton];
    for (SGRGlyphButton *button in @[_previousButton, _play, _nextButton, _shuffleButton, _repeatButton, _lyricsButton, _queueButton, _likeButton]) {
        [_content addSubview:button];
    }

    _pan = [[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(panned:)];
    _pan.delegate = self;
    [_content addGestureRecognizer:_pan];
    _tap = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(tapped:)];
    [_content addGestureRecognizer:_tap];

    _controls = SGRMiniControlTransport | SGRMiniControlShuffleRepeat | SGRMiniControlLyrics | SGRMiniControlQueue | SGRMiniControlLike;
    self.isAccessibilityElement = NO;
    return self;
}

- (UIImageView *)artworkView {
    return _artwork;
}

- (BOOL)isInline {
    return YES;
}

- (void)dealloc {
    if (_watchingArtwork) [NSNotificationCenter.defaultCenter removeObserver:self];
}

- (void)didMoveToWindow {
    [super didMoveToWindow];
    if (!self.window || _watchingArtwork) return;
    _watchingArtwork = YES;
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(kitArtworkChanged)
                                              name:SGRNowPlayingArtworkDidChangeNotification object:nil];
    [self readSettings];
    SGAddPlayerStateObserver(self);
    [self showState:SGPlayerState()];
    [self findArtwork];
    if (!_queueWatch) {
        _queueWatch = [SGQueueWatch new];
        _queueWatch.readKey = kMiniQueueChanged;
        _queueWatch.stateKey = @"spotifyglass.redesign.player.miniQueue";
        [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(queueChanged)
                                                  name:kMiniQueueChanged object:nil];
        SGAddPlayerStateObserver(_queueWatch);
    }
}

- (void)queueChanged {
    [self putCardsDown];
}

- (void)readSettings {
    _artists = (NSInteger)SGInt(SGRKeyMiniArtists, 0);
    _squareArtwork = SGHidden(SGRKeyMiniSquareArtwork);
    _artistMinimized = _artists == 2;
    NSInteger stored = (NSInteger)SGInt(SGRKeyMiniControls, -1);
    _controls = stored < 0 ? (SGRMiniControlTransport | SGRMiniControlShuffleRepeat | SGRMiniControlLyrics | SGRMiniControlQueue | SGRMiniControlLike)
                          : (SGRMiniControl)stored;
    [self showState:SGPlayerState()];
    [self setNeedsLayout];
}

- (void)environmentChanged {
    [self setNeedsLayout];
    [self showState:SGPlayerState()];
}

#pragma mark - laying it out

- (NSArray<SGRGlyphButton *> *)shownButtons {
    NSMutableArray *buttons = [NSMutableArray arrayWithArray:_transport];
    CGFloat width = CGRectGetWidth(self.bounds);
    if ((_controls & SGRMiniControlShuffleRepeat) && width >= 470) {
        [buttons addObject:_repeatButton];
        [buttons addObject:_shuffleButton];
    }
    if ((_controls & SGRMiniControlLike) && width >= 400) [buttons addObject:_likeButton];
    if ((_controls & SGRMiniControlLyrics) && width >= 340) [buttons addObject:_lyricsButton];
    if (_controls & SGRMiniControlQueue) [buttons addObject:_queueButton];
    return buttons;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    _content.frame = self.bounds;
    _content.layer.cornerRadius = CGRectGetHeight(self.bounds) / 2;
    CGFloat height = CGRectGetHeight(self.bounds);
    CGFloat side = MIN(kArtSide, height - 16);
    _artwork.frame = CGRectMake(10, (height - side) / 2, side, side);
    _artwork.layer.cornerRadius = _squareArtwork ? 0 : [self artworkRadius:side / 2];

    NSArray<SGRGlyphButton *> *buttons = [self shownButtons];
    CGFloat x = CGRectGetWidth(self.bounds) - 8;
    for (SGRGlyphButton *button in buttons) {
        x -= kButton;
        button.frame = CGRectMake(x, (height - kButton) / 2, kButton, kButton);
    }
    for (SGRGlyphButton *button in @[_shuffleButton, _repeatButton, _lyricsButton, _queueButton, _likeButton, _play, _previousButton, _nextButton]) {
        if (![buttons containsObject:button]) button.frame = CGRectZero;
    }
    CGFloat textX = CGRectGetMaxX(_artwork.frame) + 10;
    CGFloat textWidth = MAX(0, x - textX - 6);
    CGFloat titleHeight = ceil(_title.font.lineHeight);
    CGFloat artistHeight = _artistMinimized ? 0 : ceil(_artist.font.lineHeight);
    CGFloat total = titleHeight + artistHeight;
    _title.frame = CGRectMake(textX, (height - total) / 2, textWidth, titleHeight);
    _artist.frame = CGRectMake(textX, CGRectGetMaxY(_title.frame), textWidth, artistHeight);
}

- (CGFloat)artworkRadius:(CGFloat)side {
    return _squareArtwork ? 0 : MIN(8, side);
}

- (void)centreInHost {
    UIView *host = self.superview;
    if (!host) return;
    self.center = CGPointMake(CGRectGetMidX(host.bounds), CGRectGetMidY(host.bounds));
}

- (void)layoutContent {
    [self layoutSubviews];
}

#pragma mark - the song

- (NSString *)artistLineOf:(SPTPlayerTrack *)track {
    if (!track || _artists == 2) return nil;
    if (_artists == 0) return track.artistName;
    NSDictionary *metadata = track.metadata;
    NSMutableArray *names = [NSMutableArray array];
    NSString *first = metadata[@"artist_name"] ?: track.artistName;
    if (first.length) [names addObject:first];
    for (NSInteger index = 1; ; index++) {
        NSString *name = metadata[[NSString stringWithFormat:@"artist_name:%ld", (long)index]];
        if (!name.length) break;
        [names addObject:name];
    }
    return [names componentsJoinedByString:@", "];
}

- (void)showTitleOf:(SPTPlayerTrack *)track {
    _title.text = track.trackTitle;
}

- (void)showState:(SPTPlayerState *)state {
    SPTPlayerTrack *track = state.track;
    if (!track) return;
    NSString *uri = SGURIString(track.URI);
    if (uri && ![uri isEqualToString:_expectedURI]) {
        _expectedURI = uri;
        _liked = NO;
        [_likeButton.glyph setSymbol:@"heart" animated:NO];
        _likeButton.glyph.tintColor = SGRSecondary();
    }
    [self showTitleOf:track];
    _artist.text = [self artistLineOf:track];
    _shuffleOn = state.options.shufflingContext;
    _repeatCount = state.options.repeatingTrack ? 2 : state.options.repeatingContext ? 1 : 0;
    [self showPaused:state.isPaused];
    [self refreshTransport];
    [self findArtwork];
    [self setNeedsLayout];
}

- (void)showPaused:(BOOL)paused {
    [_play.glyph setSymbol:paused ? @"play.fill" : @"pause.fill" animated:YES];
    _play.accessibilityLabel = paused ? @"Play" : @"Pause";
}

- (void)refreshTransport {
    _shuffleButton.glyph.tintColor = _shuffleOn ? SGRAccent() : SGRSecondary();
    _repeatButton.glyph.tintColor = _repeatCount > 0 ? SGRAccent() : SGRSecondary();
    [_repeatButton.glyph setSymbol:_repeatCount == 2 ? @"repeat.1" : @"repeat" animated:YES];
}

- (void)playerStateDidChange:(SPTPlayerState *)state {
    [self showState:state];
}

- (void)playerDidReport:(SPTPlayerState *)state {
    [self showState:state];
}

#pragma mark - artwork

- (void)findArtwork {
    UIImage *image = SGRNowPlayingArtwork(NULL, NULL);
    if (image && image != _artwork.image) [self setArtwork:image animated:NO];
}

- (void)kitArtworkChanged {
    UIImage *image = SGRNowPlayingArtwork(NULL, NULL);
    if (image != _artwork.image) [self setArtwork:image animated:YES];
}

- (void)setArtwork:(UIImage *)image animated:(BOOL)animated {
    if (!image) return;
    UIImage *before = _artwork.image;
    if (!animated || !before || SGRReduceMotion()) {
        _artwork.image = image;
        return;
    }
    _artwork.image = image;
    if (SGRMixStageEnabled()) {
        SGRMixPlay(_artwork, before, image);
        return;
    }
    UIImageView *old = [[UIImageView alloc] initWithFrame:_artwork.frame];
    old.image = before;
    old.contentMode = _artwork.contentMode;
    old.clipsToBounds = YES;
    old.layer.cornerRadius = _artwork.layer.cornerRadius;
    old.layer.cornerCurve = kCACornerCurveContinuous;
    [_content insertSubview:old belowSubview:_artwork];
    _artwork.alpha = 0;
    SGRAnimate(SGRMotionFade, ^{
        old.alpha = 0;
        self->_artwork.alpha = 1;
    }, ^(BOOL finished) {
        [old removeFromSuperview];
    });
}

#pragma mark - the buttons

- (void)togglePlay {
    id<SPTPlayer> player = SGPlayer();
    SPTPlayerState *state = SGPlayerState();
    if (!player || !state) return;
    if (state.isPaused) [player resume:nil]; else [player pause:nil];
}

- (BOOL)sendSkip:(BOOL)next {
    id<SPTPlayer> player = SGPlayer();
    if (!player) return NO;
    if (next) [player skipToNextTrackWithOptions:nil];
    else [player skipToPreviousTrackWithOptions:nil];
    return YES;
}

- (void)skip:(BOOL)next {
    [self sendSkip:next];
}

- (void)pressShuffle {
    id<SPTPlayer> player = SGPlayer();
    if (!player) return;
    [player setShufflingContext:!_shuffleOn];
}

- (void)pressRepeat {
    id<SPTPlayer> player = SGPlayer();
    if (!player) return;
    if (_repeatCount == 0) [player setRepeatingContext:YES];
    else if (_repeatCount == 1) {
        [player setRepeatingContext:NO];
        [player setRepeatingTrack:YES];
    } else [player setRepeatingTrack:NO];
}

- (void)pressLyrics {
    // The player's lyrics are its own screen (Redesigned/Player/PlayerLyrics.x); the mini player only
    // opens the player, where the lyrics glyph is.
    if (self.onOpen) self.onOpen();
}

- (void)pressQueue {
    if (self.onOpen) self.onOpen();
}

- (void)pressLike {
    id<SPTPlayer> player = SGPlayer();
    SEL found = NULL;
    NSString *name = nil;
    for (NSString *candidate in @[@"toggleLike", @"likeCurrentTrack", @"setLiked:"]) {
        SEL selector = NSSelectorFromString(candidate);
        if (![player respondsToSelector:selector]) continue;
        found = selector;
        name = candidate;
        break;
    }
    if (!found) {
        SGLog(@"mini player: like: no like command on %@", player ? NSStringFromClass([player class]) : @"nil");
        return;
    }
    if ([name hasSuffix:@":"]) ((void (*)(id, SEL, BOOL))objc_msgSend)(player, found, YES);
    else ((void (*)(id, SEL))objc_msgSend)(player, found);
    _liked = !_liked;
    [_likeButton.glyph setSymbol:_liked ? @"heart.fill" : @"heart" animated:YES];
    _likeButton.glyph.tintColor = _liked ? SGRAccent() : SGRSecondary();
    _likeButton.accessibilityLabel = _liked ? @"Unlike" : @"Like";
}

#pragma mark - the next one coming in

- (SPTPlayerTrack *)upcomingTrack {
    id first = SGPlayerState().future.firstObject;
    Class trackClass = NSClassFromString(@"SPTPlayerTrack");
    return trackClass && [first isKindOfClass:trackClass] ? first : nil;
}

- (UIImage *)pictureFor:(SPTPlayerTrack *)track {
    if (!track) return nil;
    NSString *uri = SGURIString(track.URI);
    NSString *playing = SGURIString(SGPlayerState().track.URI);
    if (uri && [uri isEqualToString:playing]) return SGRNowPlayingArtwork(NULL, NULL);
    return nil;
}

- (UIImageView *)cardPicture:(UIView *)card {
    UIView *view = [card viewWithTag:900];
    return [view isKindOfClass:UIImageView.class] ? (UIImageView *)view : nil;
}

- (void)takeArtwork:(UIImageView *)into from:(UIImageView *)from {
    if (from.image) into.image = from.image;
}

- (UIView *)cardWithTitle:(NSString *)title artist:(NSString *)artist picture:(UIImage *)picture {
    SGRPlayerCardFace *card = [SGRPlayerCardFace new];
    card.userInteractionEnabled = NO;

    UIImageView *art = [[UIImageView alloc] initWithFrame:CGRectZero];
    art.tag = 900;
    art.image = picture;
    art.backgroundColor = [UIColor colorWithWhite:1 alpha:0.12];
    art.contentMode = UIViewContentModeScaleAspectFill;
    art.clipsToBounds = YES;
    art.layer.cornerRadius = 6;
    art.layer.cornerCurve = kCACornerCurveContinuous;
    [card addSubview:art];

    UILabel *titleLabel = [[UILabel alloc] initWithFrame:CGRectZero];
    titleLabel.tag = 901;
    titleLabel.text = title;
    titleLabel.textColor = SGRPrimary();
    titleLabel.font = SGRFont(UIFontTextStyleSubheadline, UIFontWeightSemibold, UIContentSizeCategoryExtraExtraLarge);
    titleLabel.lineBreakMode = NSLineBreakByTruncatingTail;
    [card addSubview:titleLabel];

    UILabel *artistLabel = [[UILabel alloc] initWithFrame:CGRectZero];
    artistLabel.tag = 902;
    artistLabel.text = artist;
    artistLabel.textColor = SGRSecondary();
    artistLabel.font = SGRFont(UIFontTextStyleCaption1, UIFontWeightRegular, UIContentSizeCategoryExtraLarge);
    artistLabel.lineBreakMode = NSLineBreakByTruncatingTail;
    [card addSubview:artistLabel];
    return card;
}

- (UIView *)peekCard {
    if (_peek) return _peek;
    if (_peekAsked) return nil;
    _peekAsked = YES;
    _peekTrack = [self upcomingTrack];
    if (!_peekTrack) return nil;
    _peek = [self cardWithTitle:_peekTrack.trackTitle artist:[self artistLineOf:_peekTrack] picture:[self pictureFor:_peekTrack]];
    _peek.frame = self.bounds;
    _peek.alpha = 0;
    [self insertSubview:_peek belowSubview:_content];
    return _peek;
}

- (void)layoutPeek {
    UIView *card = _peek;
    if (!card) return;
    CGFloat height = CGRectGetHeight(card.bounds), width = CGRectGetWidth(card.bounds);
    CGFloat side = MIN(32, height - 12);
    UIView *art = [card viewWithTag:900];
    art.frame = CGRectMake(8, (height - side) / 2, side, side);
    CGFloat textX = CGRectGetMaxX(art.frame) + 8;
    CGFloat textWidth = MAX(0, width - textX - 10);
    CGFloat titleHeight = ceil(((UILabel *)[card viewWithTag:901]).font.lineHeight);
    CGFloat artistHeight = ceil(((UILabel *)[card viewWithTag:902]).font.lineHeight);
    CGFloat total = titleHeight + artistHeight;
    [card viewWithTag:901].frame = CGRectMake(textX, (height - total) / 2, textWidth, titleHeight);
    [card viewWithTag:902].frame = CGRectMake(textX, (height - total) / 2 + titleHeight, textWidth, artistHeight);
}

- (void)putCardsDown {
    [_peek removeFromSuperview];
    _peek = nil;
    _peekTrack = nil;
    _peekAsked = NO;
    _landing = NO;
}

- (BOOL)changeSongTo:(SPTPlayerTrack *)track {
    NSString *uri = SGURIString(track.URI);
    if (!uri) return NO;
    _expectedURI = uri;
    [self showTitleOf:track];
    _artist.text = [self artistLineOf:track];
    return YES;
}

- (BOOL)holdsForExpected:(NSString *)uri {
    return _expectedURI.length > 0 && [uri isEqualToString:_expectedURI];
}

- (void)rollBackTo:(SPTPlayerTrack *)track why:(NSString *)why {
    SGLog(@"mini player: rolling back to %@: %@", track.trackTitle, why);
    [self changeSongTo:track];
}

- (void)land:(BOOL)next {
    _landing = YES;
    UIView *card = _peek;
    if (!card) return;
    [UIView animateWithDuration:0.2 delay:0 options:UIViewAnimationOptionCurveEaseOut animations:^{
        card.center = self->_content.center;
        card.alpha = 1;
        self->_content.alpha = 0;
        self->_content.transform = CGAffineTransformMakeScale(0.9, 0.9);
    } completion:^(BOOL finished) {
        [self skip:next];
        [self putCardsDown];
        self->_content.alpha = 1;
        self->_content.transform = CGAffineTransformIdentity;
    }];
}

#pragma mark - taps, swipes and pulls

- (void)tapped:(UITapGestureRecognizer *)tap {
    CGPoint point = [tap locationInView:_content];
    for (SGRGlyphButton *button in _content.subviews) {
        if (![button isKindOfClass:SGRGlyphButton.class] || button.hidden) continue;
        if (CGRectContainsPoint(button.frame, point)) return;
    }
    if (self.onOpen) self.onOpen();
}

- (BOOL)gestureRecognizerShouldBegin:(UIGestureRecognizer *)gesture {
    if (gesture == _pan) {
        CGPoint speed = [_pan velocityInView:self];
        return fabs(speed.x) > fabs(speed.y);
    }
    return YES;
}

- (void)panned:(UIPanGestureRecognizer *)pan {
    CGPoint move = [pan translationInView:self];
    switch (pan.state) {
        case UIGestureRecognizerStateBegan:
            _swiping = YES;
            break;
        case UIGestureRecognizerStateChanged: {
            CGFloat x = MAX(-140, MIN(140, move.x));
            _content.transform = CGAffineTransformMakeTranslation(x, 0);
            UIView *card = [self peekCard];
            if (card) {
                CGFloat width = CGRectGetWidth(self.bounds);
                CGFloat offset = x < 0 ? width : -width;
                card.frame = CGRectOffset(self.bounds, offset + x * 0.85, 0);
                card.alpha = MIN(1, fabs(x) / 60);
                [self layoutPeek];
            }
            break;
        }
        case UIGestureRecognizerStateEnded:
        case UIGestureRecognizerStateCancelled: {
            CGFloat speed = [pan velocityInView:self].x;
            BOOL next = move.x < 0;
            BOOL far = fabs(move.x) > 45 || fabs(speed) > 450;
            _swiping = NO;
            if (far) {
                [self land:next];
            } else {
                [self putCardsDown];
                [UIView animateWithDuration:0.2 animations:^{
                    self->_content.transform = CGAffineTransformIdentity;
                }];
            }
            break;
        }
        default:
            break;
    }
}

// The player opening: the capsule shrinks and fades as far as the finger has pulled.
- (void)pull:(CGFloat)distance width:(CGFloat)width {
    CGFloat t = MAX(0, MIN(1, distance / MAX(1, width)));
    _content.transform = CGAffineTransformMakeScale(1 - 0.12 * t, 1 - 0.12 * t);
    _content.alpha = 1 - 0.5 * t;
}

- (CGFloat)depthAbout:(CGFloat)depth {
    return MAX(0, MIN(1, depth));
}

- (CGFloat)commitFraction {
    return 0.4;
}

- (BOOL)swipeSkips {
    return YES;
}

@end

#pragma mark - the grabber

@implementation SGRPlayerGrabber {
    UIView *_bar;
}

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (!self) return nil;
    _bar = [UIView new];
    _bar.userInteractionEnabled = NO;
    _bar.backgroundColor = [UIColor.whiteColor colorWithAlphaComponent:0.35];
    _bar.layer.cornerRadius = 2.5;
    [self addSubview:_bar];
    [self addTarget:self action:@selector(sgr_close) forControlEvents:UIControlEventTouchUpInside];
    self.isAccessibilityElement = YES;
    self.accessibilityLabel = @"Close player";
    self.accessibilityTraits = UIAccessibilityTraitButton;
    return self;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    _bar.frame = CGRectMake((CGRectGetWidth(self.bounds) - 36) / 2, (CGRectGetHeight(self.bounds) - 5) / 2, 36, 5);
}

- (BOOL)pointInside:(CGPoint)point withEvent:(UIEvent *)event {
    return CGRectContainsPoint(CGRectInset(self.bounds, -12, -12), point);
}

- (void)setHighlighted:(BOOL)highlighted {
    [super setHighlighted:highlighted];
    _bar.alpha = highlighted ? 0.5 : 1;
}

- (void)sgr_close {
    if (self.onClose) self.onClose();
}

- (BOOL)accessibilityActivate {
    [self sgr_close];
    return YES;
}

@end

#pragma mark - the top right more

@implementation SGRPlayerTopMore {
    SGRGlyphButton *_more;
}

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (!self) return nil;
    __weak SGRPlayerTopMore *weakSelf = self;
    _more = [SGRGlyphButton buttonWithSymbol:@"ellipsis" pointSize:17 title:@"More"];
    _more.onTap = ^{ if (weakSelf.onTap) weakSelf.onTap(); };
    [self addSubview:_more];
    return self;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    _more.frame = self.bounds;
}

- (NSString *)accessibilityLabel {
    return @"More";
}

- (BOOL)accessibilityActivate {
    if (self.onTap) self.onTap();
    return YES;
}

@end

#pragma mark - the settings row

@implementation SGRPlayerSpotifyTopRow

- (NSString *)subtitle {
    return SGRMiniPlayerEnabled() ? @"The mod's mini player replaces the bar's content"
                                  : @"Spotify's own now playing bar";
}

@end

#pragma mark - on the bar

void SGRMiniPlayerAttach(UIViewController *container, UIView *bar, UIView *card, CGRect frame) {
    static char kMiniKey;
    if (!bar) return;
    UIView *host = container.view ?: bar;
    SGRMiniPlayer *mini = objc_getAssociatedObject(host, &kMiniKey);
    if (!SGRMiniPlayerEnabled()) {
        if (mini) {
            [mini removeFromSuperview];
            objc_setAssociatedObject(host, &kMiniKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        }
        card.alpha = 1;
        return;
    }
    if (CGRectIsNull(frame) || CGRectIsEmpty(frame)) return;
    if (!mini) {
        mini = [[SGRMiniPlayer alloc] initWithFrame:frame];
        mini.onOpen = ^{
            if (!SGRPlayerPullOpen()) SGLog(@"mini player: no way into the player from the bar");
        };
        objc_setAssociatedObject(host, &kMiniKey, mini, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        [host addSubview:mini];
    }
    mini.frame = frame;
    [host bringSubviewToFront:mini];
    // The bar's own content stays in place and keeps its gesture; it is only kept out of sight under
    // the capsule, which draws the same cover, title and transport itself.
    if (card.alpha != 0) card.alpha = 0;
}
