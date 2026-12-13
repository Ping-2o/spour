// Spatial voice's settings and preview (SGRSpatialVoice.h). Values live in the mod's own defaults,
// like every other switch, and the page is built from the same rows as the rest of Mod Settings.
#import "SGRSpatialVoice.h"
#import "SGRSpatialVoiceScene.h"
#import <Metal/Metal.h>
#import "Core/SGCore.h"
#import "Settings/SGModPage.h"
#import "Settings/SGPageStyle.h"
#import "Shared/Sing/SGSingController.h"
#import "Redesigned/Kit/SGRTokens.h"

static double number(NSString *key, double fallback) {
    id stored = [NSUserDefaults.standardUserDefaults objectForKey:key];
    return stored ? [stored doubleValue] : fallback;
}

BOOL SGRSpatialVoiceOn(void) { return SGFlag(SGRKeySpatialVoice, NO); }
double SGRSpatialVoiceDistance(void) { return number(SGRKeySpatialVoiceDistance, 1.5); }
double SGRSpatialVoiceRoom(void) { return number(SGRKeySpatialVoiceRoom, 0.2); }
double SGRSpatialVoiceWidth(void) { return number(SGRKeySpatialVoiceWidth, 1.0); }
BOOL SGRSpatialVoiceBack(void) { return SGFlag(SGRKeySpatialVoiceBack, YES); }
double SGRSpatialVoiceBackTenths(void) { return number(SGRKeySpatialVoiceBackTenths, 20); }

static NSString *backText(double tenths) {
    if (tenths <= 0) return @"Never";
    if (tenths < 10) return [NSString stringWithFormat:@"After %.1f s", tenths / 10];
    return [NSString stringWithFormat:@"After %ld s", (long)lround(tenths / 10)];
}

static NSString *roomText(double room) {
    return room <= 0.01 ? @"Dry" : [NSString stringWithFormat:@"%ld %%", (long)lround(room * 100)];
}

static NSString *widthText(double width) {
    return [NSString stringWithFormat:@"%ld %%", (long)lround(width * 100)];
}

UIViewController *SGRSpatialVoiceSettingsPage(void) {
    NSMutableArray<SGModRow *> *sound = [NSMutableArray array];

    SGModRow *on = SGOptionRow(@"Spatial voice", @"Place the song around you, and keep it there as you turn", SGRKeySpatialVoice);
    SGModRow *sing = SGActionRow(@"Turn on Sing", @"Spatial voice works while Sing is on", ^{
        SGSingSetEnabled(YES);
    });
    sing.visible = ^BOOL { return !SGSingAvailable(); };

    SGModRow *distance = SGSliderRow(@"Distance", @"How far in front of you the voice sits", 0.5, 5, 0.1,
        ^double { return SGRSpatialVoiceDistance(); },
        ^(double value) { [NSUserDefaults.standardUserDefaults setDouble:value forKey:SGRKeySpatialVoiceDistance]; },
        ^NSString *(double value) { return [NSString stringWithFormat:@"%.1f m", value]; });

    SGModRow *width = SGSliderRow(@"Instruments width", @"How far the instruments spread around the voice", 0, 2, 0.05,
        ^double { return SGRSpatialVoiceWidth(); },
        ^(double value) { [NSUserDefaults.standardUserDefaults setDouble:value forKey:SGRKeySpatialVoiceWidth]; },
        ^NSString *(double value) { return widthText(value); });

    SGModRow *room = SGSliderRow(@"Room", @"How much of the room you hear around the song", 0, 1, 0.05,
        ^double { return SGRSpatialVoiceRoom(); },
        ^(double value) { [NSUserDefaults.standardUserDefaults setDouble:value forKey:SGRKeySpatialVoiceRoom]; },
        ^NSString *(double value) { return roomText(value); });

    [sound addObjectsFromArray:@[distance, width, room]];

    SGModRow *back = SGSwitchRow(@"Back in front", @"The voice returns to the front after a while", SGRKeySpatialVoiceBack);
    back.defaultOn = YES;
    SGModRow *tenths = SGSliderRow(@"After", @"How long it takes to come back", 0, 50, 1,
        ^double { return SGRSpatialVoiceBackTenths(); },
        ^(double value) { [NSUserDefaults.standardUserDefaults setDouble:value forKey:SGRKeySpatialVoiceBackTenths]; },
        ^NSString *(double value) { return backText(value); });
    tenths.visible = ^BOOL { return SGRSpatialVoiceBack(); };
    [sound addObjectsFromArray:@[back, tenths]];

    NSString *footer = @"Works while Sing is on, with AirPods that track your head. If Spatialize Stereo is on for "
        "them in Control Center, turn it off there, or the song is placed twice.";

    NSMutableArray<SGModSection *> *sections = [NSMutableArray array];
    if (!SGSingSupported()) {
        SGModRow *needs = SGStatRow(@"Spatial voice", ^NSString *{ return @"Needs iOS 18"; });
        [sections addObject:SGNotedSection(@"Spatial voice", @[needs], footer)];
    } else {
        [sections addObject:SGSection(@"Spatial voice", @[on, sing])];
        [sections addObject:SGNotedSection(@"Sound", sound, footer)];
    }
    return [[SGModPage alloc] initWithTitle:@"Spatial voice" intro:nil sections:sections footer:nil];
}

@implementation SGRSpatialVoiceCardView {
    UILabel *_caption, *_hint;
    SGRSpatialVoiceScene *_scene;
}

- (instancetype)initWithFrame:(CGRect)frame {
    if (!(self = [super initWithFrame:frame])) return nil;
    self.backgroundColor = UIColor.clearColor;
    self.isAccessibilityElement = YES;
    self.accessibilityTraits = UIAccessibilityTraitImage;
    _caption = [self labelWithText:@"Spatial voice preview" font:SGRFont(UIFontTextStyleSubheadline, UIFontWeightSemibold, UIContentSizeCategoryAccessibilityMedium) color:SGRPrimary()];
    _hint = [self labelWithText:@"Preview. With Sing on and AirPods in, it follows your head" font:SGRFont(UIFontTextStyleCaption2, UIFontWeightRegular, UIContentSizeCategoryAccessibilityMedium) color:SGRSecondary()];
    [self addSubview:_caption];
    [self addSubview:_hint];
    [self refresh];
    return self;
}

- (UILabel *)labelWithText:(NSString *)text font:(UIFont *)font color:(UIColor *)color {
    UILabel *label = [UILabel new];
    label.text = text;
    label.font = font;
    label.textColor = color;
    label.numberOfLines = 0;
    return label;
}

- (CGSize)intrinsicContentSize { return CGSizeMake(UIViewNoIntrinsicMetric, 168); }

- (void)refresh {
    double width = SGRSpatialVoiceWidth(), distance = SGRSpatialVoiceDistance();
    self.accessibilityLabel = [NSString stringWithFormat:@"Spatial voice preview. Voice %.1f metres ahead, instruments %@ wide.",
                               distance, widthText(width)];
    [_scene refresh];
    [self setNeedsLayout];
    [self setNeedsDisplay];
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGRect bounds = self.bounds;
    CGSize caption = [_caption sizeThatFits:CGSizeMake(CGRectGetWidth(bounds), CGFLOAT_MAX)];
    _caption.frame = CGRectMake(0, 0, CGRectGetWidth(bounds), caption.height);
    CGSize hint = [_hint sizeThatFits:CGSizeMake(CGRectGetWidth(bounds), CGFLOAT_MAX)];
    _hint.frame = CGRectMake(0, CGRectGetHeight(bounds) - hint.height, CGRectGetWidth(bounds), hint.height);

    // The Metal scene sits in the field between the two labels, where the still preview is drawn;
    // without a Metal device the still drawing stays.
    CGRect field = CGRectInset(bounds, 0, 28);
    if (!_scene && CGRectGetHeight(field) >= 20 && MTLCreateSystemDefaultDevice()) {
        _scene = [[SGRSpatialVoiceScene alloc] initWithFrame:field];
        _scene.accent = SGRAccent();
        _scene.look = ^SGRSpatialVoiceLook { return SGRSpatialVoiceLookNow(); };
        // No live audio in the settings preview: the scene shows a quiet voice and instruments.
        _scene.levels = ^simd_float2 { return simd_make_float2(0.25f, 0.25f); };
        _scene.isAccessibilityElement = NO;
        _scene.accessibilityElementsHidden = YES;
        [self insertSubview:_scene belowSubview:_caption];
    }
    _scene.frame = field;
    _scene.visibleRect = field;
}

// The still preview: a head seen from above, the voice ahead of it, and the instruments spread to
// either side by the width setting. Distance pulls the voice further up the card. The Metal scene
// draws it when there is one.
- (void)drawRect:(CGRect)rect {
    if (_scene) return;
    CGContextRef context = UIGraphicsGetCurrentContext();
    if (!context) return;
    CGRect field = CGRectInset(self.bounds, 0, 28);
    if (CGRectGetHeight(field) < 20) return;
    CGPoint head = CGPointMake(CGRectGetMidX(field), CGRectGetMaxY(field) - 12);
    CGFloat radius = MIN(10, CGRectGetHeight(field) / 6);
    double distance = SGRSpatialVoiceDistance(), width = SGRSpatialVoiceWidth();

    [SGRSecondary() setStroke];
    CGContextSetLineWidth(context, 1);
    CGContextStrokeEllipseInRect(context, CGRectMake(head.x - radius, head.y - radius, radius * 2, radius * 2));

    // The voice sits ahead of the head, up to most of the field away.
    CGFloat reach = MIN(CGRectGetHeight(field) - radius * 2 - 8, 16 + distance * 14);
    CGPoint voice = CGPointMake(head.x, head.y - radius - reach);
    [SGRAccent() setFill];
    CGContextFillEllipseInRect(context, CGRectMake(voice.x - 5, voice.y - 5, 10, 10));

    // The instruments spread by width, a step behind the voice.
    CGFloat spread = MIN(CGRectGetWidth(field) / 2 - 8, 10 + width * 26);
    [SGRTertiary() setFill];
    for (NSInteger i = -1; i <= 1; i += 2) {
        CGPoint instrument = CGPointMake(voice.x + i * spread, voice.y + 10);
        CGContextFillEllipseInRect(context, CGRectMake(instrument.x - 3, instrument.y - 3, 6, 6));
    }
}

@end
