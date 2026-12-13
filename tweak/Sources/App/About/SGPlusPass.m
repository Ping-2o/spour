// The Plus pass: the membership card drawn in Metal (with a still fallback), the facts on it, its
// ticker and the account page that shows it. Ported from Chroma's SGPass*/SGPlus*/SGAccountPage
// family; Spour has no Plus service, so the facts come out empty until one is filled in.
#import <UIKit/UIKit.h>
#import <Metal/Metal.h>
#import <QuartzCore/CAMetalLayer.h>
#import <AuthenticationServices/AuthenticationServices.h>
#import "Core/SGCore.h"
#import "Settings/SGPage.h"
#import "Settings/SGModPage.h"
#import "Settings/SGPageStyle.h"
#import "Shared/Updater/SGUpdater.h"

#pragma mark - facts

@interface SGPassFacts : NSObject
@property (nonatomic, copy) NSString *member;
@property (nonatomic, copy) NSString *since;
@property (nonatomic, copy) NSString *untilLabel;
@property (nonatomic) BOOL renews;
@property (nonatomic, copy) NSString *untilValue;
@property (nonatomic, copy) NSString *plan;
@property (nonatomic, copy) NSString *number;
@property (nonatomic) unsigned int seed;
@property (nonatomic) BOOL paused;
- (BOOL)isEqualToFacts:(SGPassFacts *)other;
@end

@implementation SGPassFacts
- (BOOL)isEqualToFacts:(SGPassFacts *)other {
    if (!other) return NO;
    return (self.member == other.member || [self.member isEqualToString:other.member]) &&
           (self.since == other.since || [self.since isEqualToString:other.since]) &&
           (self.untilLabel == other.untilLabel || [self.untilLabel isEqualToString:other.untilLabel]) &&
           self.renews == other.renews &&
           (self.untilValue == other.untilValue || [self.untilValue isEqualToString:other.untilValue]) &&
           (self.plan == other.plan || [self.plan isEqualToString:other.plan]) &&
           (self.number == other.number || [self.number isEqualToString:other.number]) &&
           self.seed == other.seed && self.paused == other.paused;
}
@end

#pragma mark - metal

@interface SGPassMetalView : UIView
@end

@implementation SGPassMetalView
+ (Class)layerClass { return CAMetalLayer.class; }
@end

typedef struct { float x, y, z, w; } SGPassPose;

@interface SGPassRenderer : NSObject
@property (nonatomic, readonly) BOOL ready;
@property (nonatomic) BOOL lightPage;
- (instancetype)initWithDevice:(id<MTLDevice>)device facts:(SGPassFacts *)facts width:(double)width
                        scale:(double)scale done:(void (^)(BOOL ok))done;
- (void)encodePose:(SGPassPose)pose center:(CGPoint)center scale:(float)scale
            target:(id<MTLTexture>)target buffer:(id<MTLBuffer>)buffer;
@end

@implementation SGPassRenderer {
    id<MTLRenderPipelineState> _pipeline;
    id<MTLTexture> _print, _material, _wear;
    double _width;
    BOOL _lightPage;
}

- (instancetype)initWithDevice:(id<MTLDevice>)device facts:(SGPassFacts *)facts width:(double)width
                        scale:(double)scale done:(void (^)(BOOL))done {
    if (!(self = [super init])) return nil;
    _width = width;
    _lightPage = YES;
    // The card's shader is a resource of Chroma's build, not of its binary, so there is nothing to
    // compile here yet. The renderer is ready once a pipeline has been made.
    _pipeline = nil;
    if (done) done(_pipeline != nil);
    return self;
}

- (BOOL)ready { return _pipeline != nil; }
- (BOOL)lightPage { return _lightPage; }
- (void)setLightPage:(BOOL)lightPage { _lightPage = lightPage; }

- (void)encodePose:(SGPassPose)pose center:(CGPoint)center scale:(float)scale
            target:(id<MTLTexture>)target buffer:(id<MTLBuffer>)buffer {
    // An encoder pass would go here once there is a pipeline. The pose is kept for the caller's
    // own use in the meantime.
    (void)pose; (void)center; (void)scale; (void)target; (void)buffer;
}

@end

#pragma mark - the card

@class SGPlusPassCardView;

@interface SGPassTicker : NSObject
@property (nonatomic, weak) SGPlusPassCardView *view;
- (void)tick:(CADisplayLink *)link;
@end

@interface SGPlusPassCardView : UIView <UIGestureRecognizerDelegate>
@property (nonatomic, readonly) SGPassFacts *facts;
- (instancetype)initWithFacts:(SGPassFacts *)facts;
- (void)rest;
- (BOOL)wantsMetal;
- (BOOL)moves;
- (double)scale;
- (void)build;
- (void)buildMetal;
- (void)startLink;
- (void)stopLink;
- (void)pace:(int)pace;
- (void)startMotion;
- (void)stopMotion;
- (void)wentAway;
- (void)cameBack;
- (void)powerChanged;
- (BOOL)seen;
- (void)turn:(float)angle;
- (void)tick:(CADisplayLink *)link;
- (void)introIfDue;
- (void)drawNow;
- (void)draw;
- (void)fingerPose:(float *)pose;
- (BOOL)leans;
- (void)press:(CGPoint)point;
- (void)letGo;
- (void)dragged:(UIPanGestureRecognizer *)pan;
- (void)tapped:(UITapGestureRecognizer *)tap;
@end

@implementation SGPlusPassCardView {
    UIView *_still;
    SGPassMetalView *_metal;
    SGPassRenderer *_renderer;
    CADisplayLink *_link;
    SGPassTicker *_ticker;
    CGRect _card;
    double _builtWidth;
    BOOL _background, _drewOnce, _motionOn, _referenced, _introDue, _pressed, _covered;
    int _pace, _idle, _coverCheck;
    SGPassPose _reference;
    float _state[5], _speed[5], _drawn[5];
    CGPoint _finger;
    double _downAt, _last;
    UIPanGestureRecognizer *_pan;
    UITapGestureRecognizer *_tap;
    UIImpactFeedbackGenerator *_haptic;
    SGPassFacts *_facts;
    CAGradientLayer *_shine;
    UILabel *_name, *_plan, *_until, *_number;
}

- (instancetype)initWithFacts:(SGPassFacts *)facts {
    if (!(self = [super initWithFrame:CGRectZero])) return nil;
    _facts = facts;
    _pace = 60;
    _background = YES;
    _introDue = YES;
    self.backgroundColor = UIColor.clearColor;
    self.layer.cornerRadius = 22;
    self.clipsToBounds = YES;
    _ticker = [SGPassTicker new];
    _ticker.view = self;
    _pan = [[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(dragged:)];
    _pan.delegate = self;
    [self addGestureRecognizer:_pan];
    _tap = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(tapped:)];
    _tap.delegate = self;
    [self addGestureRecognizer:_tap];
    _haptic = [[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleLight];
    _state[0] = 1; _drawn[0] = 1;
    [self build];
    return self;
}

- (void)dealloc { [_link invalidate]; }
- (SGPassFacts *)facts { return _facts; }
- (double)scale { return UIScreen.mainScreen.scale; }
- (BOOL)moves { return !UIAccessibilityIsReduceMotionEnabled(); }
- (BOOL)wantsMetal { return MTLCreateSystemDefaultDevice() != nil && self.moves; }
- (BOOL)leans { return self.moves; }
- (BOOL)seen { return [NSUserDefaults.standardUserDefaults boolForKey:@"spotifyglass.pass.seen"]; }

- (void)rest {
    for (int i = 0; i < 5; i++) { _state[i] = 0; _speed[i] = 0; }
    _state[0] = 1;
    _pressed = NO;
    [self draw];
}

- (void)build {
    for (UIView *view in self.subviews) [view removeFromSuperview];
    _still = [[UIView alloc] initWithFrame:self.bounds];
    _still.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    [self addSubview:_still];
    _shine = [CAGradientLayer layer];
    _shine.colors = @[(__bridge id)[UIColor colorWithRed:0.99 green:0.72 blue:0.30 alpha:1].CGColor,
                      (__bridge id)[UIColor colorWithRed:0.55 green:0.25 blue:0.85 alpha:1].CGColor,
                      (__bridge id)[UIColor colorWithRed:0.16 green:0.55 blue:0.95 alpha:1].CGColor];
    _shine.startPoint = CGPointMake(0, 0);
    _shine.endPoint = CGPointMake(1, 1);
    [_still.layer addSublayer:_shine];
    _still.layer.cornerRadius = 22;
    _still.clipsToBounds = YES;

    _name = [UILabel new];
    _name.font = [UIFont systemFontOfSize:20 weight:UIFontWeightBold];
    _name.textColor = UIColor.whiteColor;
    _plan = [UILabel new];
    _plan.font = [UIFont systemFontOfSize:13 weight:UIFontWeightSemibold];
    _plan.textColor = [UIColor colorWithWhite:1 alpha:0.85];
    _until = [UILabel new];
    _until.font = [UIFont monospacedDigitSystemFontOfSize:12 weight:UIFontWeightMedium];
    _until.textColor = [UIColor colorWithWhite:1 alpha:0.8];
    _number = [UILabel new];
    _number.font = [UIFont monospacedDigitSystemFontOfSize:12 weight:UIFontWeightRegular];
    _number.textColor = [UIColor colorWithWhite:1 alpha:0.7];
    for (UILabel *label in @[_name, _plan, _until, _number]) [_still addSubview:label];
    [self draw];
}

- (void)buildMetal {
    if (!self.wantsMetal) return;
    if (_metal) return;
    id<MTLDevice> device = MTLCreateSystemDefaultDevice();
    _metal = [[SGPassMetalView alloc] initWithFrame:self.bounds];
    _metal.userInteractionEnabled = NO;
    _metal.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    [self insertSubview:_metal atIndex:0];
    _renderer = [[SGPassRenderer alloc] initWithDevice:device facts:_facts width:_builtWidth scale:self.scale done:^(BOOL ok) {
        if (!ok) [self->_metal removeFromSuperview];
    }];
}

- (void)layoutSubviews {
    [super layoutSubviews];
    _card = CGRectInset(self.bounds, 8, 8);
    if (fabs(self.bounds.size.width - _builtWidth) > 0.5) {
        _builtWidth = self.bounds.size.width;
        [self build];
    }
    _still.frame = self.bounds;
    _shine.frame = _still.bounds;
    CGFloat width = _card.size.width, inset = 18;
    _name.frame = CGRectMake(inset, _card.size.height - 90, width - inset * 2, 26);
    _plan.frame = CGRectMake(inset, CGRectGetMaxY(_name.frame), width - inset * 2, 18);
    _until.frame = CGRectMake(inset, CGRectGetMaxY(_plan.frame) + 2, width - inset * 2, 16);
    _number.frame = CGRectMake(inset, _card.size.height - 26, width - inset * 2, 14);
    [self introIfDue];
}

- (void)didMoveToWindow {
    if (self.window) [self startLink]; else [self stopLink];
}

- (void)startLink {
    if (_link || !self.moves) return;
    _link = [CADisplayLink displayLinkWithTarget:_ticker selector:@selector(tick:)];
    _link.preferredFramesPerSecond = _pace;
    [_link addToRunLoop:NSRunLoop.mainRunLoop forMode:NSRunLoopCommonModes];
    _motionOn = YES;
}

- (void)stopLink {
    [_link invalidate];
    _link = nil;
    _motionOn = NO;
}

- (void)pace:(int)pace {
    _pace = MAX(15, MIN(120, pace));
    _link.preferredFramesPerSecond = _pace;
}

- (void)startMotion { [self startLink]; }
- (void)stopMotion { [self stopLink]; }
- (void)wentAway { _covered = YES; [self stopLink]; }
- (void)cameBack { _covered = NO; [self startLink]; }
- (void)powerChanged { [self pace:NSProcessInfo.processInfo.lowPowerModeEnabled ? 30 : 60]; }

- (void)turn:(float)angle {
    _state[2] = MIN(0.4, MAX(-0.4, angle));
    [self draw];
}

- (void)tick:(CADisplayLink *)link {
    if (!self.moves || _covered || !self.window) return;
    double now = CACurrentMediaTime();
    double delta = _last ? MIN(1.0 / 15.0, now - _last) : 1.0 / 60.0;
    _last = now;
    for (int i = 0; i < 5; i++) {
        float stiffness = 140, damping = 18;
        _speed[i] += (float)((0 - _state[i]) * stiffness - _speed[i] * damping) * (float)delta;
        _state[i] += _speed[i] * (float)delta;
    }
    [self draw];
    (void)link;
}

- (void)introIfDue {
    if (!_introDue) return;
    _introDue = NO;
    [NSUserDefaults.standardUserDefaults setBool:YES forKey:@"spotifyglass.pass.seen"];
    _state[3] = 1;
}

- (void)drawNow { [self draw]; }

- (void)draw {
    float leanX = _state[1], leanY = _state[2];
    CATransform3D transform = CATransform3DIdentity;
    transform.m34 = -1.0 / 900.0;
    transform = CATransform3DRotate(transform, leanX * 0.5, 1, 0, 0);
    transform = CATransform3DRotate(transform, leanY * 0.5, 0, 1, 0);
    _still.layer.transform = transform;
    _name.text = _facts.member.length ? _facts.member : @"Not signed in";
    _plan.text = _facts.plan.length ? _facts.plan : @"Spour Plus";
    _until.text = _facts.untilValue.length ? [NSString stringWithFormat:@"%@ %@", _facts.untilLabel ?: @"Until", _facts.untilValue]
                                          : @"Sign in to see your plan";
    _number.text = _facts.number.length ? _facts.number : @"";
    _drewOnce = YES;
    for (int i = 0; i < 5; i++) _drawn[i] = _state[i];
}

- (void)fingerPose:(float *)pose {
    if (!pose) return;
    for (int i = 0; i < 5; i++) pose[i] = _state[i];
}

- (void)press:(CGPoint)point {
    _pressed = YES;
    _finger = point;
    _downAt = CACurrentMediaTime();
    [_haptic prepare];
    _state[4] = 1;
    [self draw];
}

- (void)letGo {
    if (!_pressed) return;
    _pressed = NO;
    _state[4] = 0;
    if (CACurrentMediaTime() - _downAt < 0.2) [_haptic impactOccurred];
    [self draw];
}

- (void)touchesBegan:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event { [self press:[touches.anyObject locationInView:self]]; }
- (void)touchesMoved:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event {
    _finger = [touches.anyObject locationInView:self];
    _state[1] = (float)(_finger.x / MAX(1, self.bounds.size.width) - 0.5) * 2;
    _state[2] = (float)(_finger.y / MAX(1, self.bounds.size.height) - 0.5) * 2;
    [self draw];
}
- (void)touchesEnded:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event { [self letGo]; }
- (void)touchesCancelled:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event { [self letGo]; }

- (void)dragged:(UIPanGestureRecognizer *)pan {
    CGPoint point = [pan locationInView:self];
    if (pan.state == UIGestureRecognizerStateBegan) [self press:point];
    _state[1] = (float)(point.x / MAX(1, self.bounds.size.width) - 0.5) * 2;
    _state[2] = (float)(point.y / MAX(1, self.bounds.size.height) - 0.5) * 2;
    if (pan.state == UIGestureRecognizerStateEnded || pan.state == UIGestureRecognizerStateCancelled) [self letGo];
    [self draw];
}

- (void)tapped:(UITapGestureRecognizer *)tap { [self turn:_state[2] > 0 ? -0.3 : 0.3]; }

- (BOOL)gestureRecognizer:(UIGestureRecognizer *)gestureRecognizer shouldReceiveTouch:(UITouch *)touch { return YES; }
- (BOOL)gestureRecognizerShouldBegin:(UIGestureRecognizer *)gestureRecognizer { return self.moves; }
- (BOOL)gestureRecognizer:(UIGestureRecognizer *)gestureRecognizer shouldBeRequiredToFailByGestureRecognizer:(UIGestureRecognizer *)other { return NO; }

@end

@implementation SGPassTicker
- (void)tick:(CADisplayLink *)link { [self.view tick:link]; }
@end

#pragma mark - checkout anchor

@interface SGPlusCheckoutAnchor : NSObject <ASWebAuthenticationPresentationContextProviding>
- (ASPresentationAnchor)presentationAnchorForWebAuthenticationSession:(ASWebAuthenticationSession *)session;
@end

@implementation SGPlusCheckoutAnchor
- (ASPresentationAnchor)presentationAnchorForWebAuthenticationSession:(ASWebAuthenticationSession *)session {
    for (UIScene *scene in UIApplication.sharedApplication.connectedScenes) {
        if ([scene isKindOfClass:UIWindowScene.class]) {
            for (UIWindow *window in ((UIWindowScene *)scene).windows) if (window.isKeyWindow) return window;
            if (((UIWindowScene *)scene).windows.firstObject) return ((UIWindowScene *)scene).windows.firstObject;
        }
    }
    return nil;
}
@end

#pragma mark - account page

@interface SGAccountPageController : SGModPage
@end

@implementation SGAccountPageController {
    SGPlusPassCardView *_pass;
}

- (instancetype)init {
    SGPassFacts *facts = [SGPassFacts new];
    SGModRow *signIn = SGActionRow(@"Sign In…", @"With your account", ^{
        UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"Sign In"
            message:@"The account service isn't set up in this build." preferredStyle:UIAlertControllerStyleAlert];
        [alert addAction:[UIAlertAction actionWithTitle:@"OK" style:UIAlertActionStyleCancel handler:nil]];
        [SGTopController() presentViewController:alert animated:YES completion:nil];
    });
    SGModRow *plan = SGStatRow(@"Plan", ^NSString *{ return facts.plan.length ? facts.plan : @"None"; });
    SGModRow *renews = SGStatRow(@"Renews", ^NSString *{ return facts.untilValue.length ? facts.untilValue : @"—"; });
    SGModRow *member = SGStatRow(@"Member since", ^NSString *{ return facts.since.length ? facts.since : @"—"; });
    if (!(self = [super initWithTitle:@"Account" intro:nil
        sections:@[SGSection(nil, @[signIn]), SGSection(nil, @[plan, renews, member])]
        footer:@"Chroma Plus is a subscription of chroma.pw; this build has no service to ask."])) return nil;
    _pass = [[SGPlusPassCardView alloc] initWithFacts:facts];
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = SGPageBackground();
    self.tableView.backgroundColor = SGPageBackground();
    self.tableView.tableHeaderView = _pass;
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    CGFloat width = self.tableView.bounds.size.width;
    CGFloat height = MAX(210, width * 0.6);
    if (_pass.frame.size.width != width || _pass.frame.size.height != height) {
        _pass.frame = CGRectMake(0, 0, width, height);
        self.tableView.tableHeaderView = _pass;
    }
}

@end

UIViewController *SGAccountPage(void) {
    return [[SGAccountPageController alloc] init];
}
