// The account drawer and the social views, ported from Chroma: the letter avatar and the saved face,
// the profile's picture, the drawer's header, rows, saved accounts and slots, the messages card laid
// over the list, and the page that presents it. The account is read from this iPhone
// (spotifyglass.account.profile), never from chroma.pw, and every link is opened in the browser.
#import "App/Account/Account.h"
#import "Settings/SGPage.h"
#import "Redesigned/Hub/Hub.h"

@class SGRDrawerAboutPage, SGRDrawerAccountPage;
@interface SGRDrawerAboutPage : UIViewController
@end
@interface SGRDrawerAccountPage : UIViewController
@end
@interface SGRDrawerLook () <UITableViewDataSource, UITableViewDelegate>
@end

static UILabel *sgAccountLabel(NSString *text, UIFont *font, UIColor *color) {
    UILabel *label = [UILabel new];
    label.text = text;
    label.font = font;
    label.textColor = color;
    label.numberOfLines = 1;
    return label;
}

static NSString *sgAccountInitial(NSString *name) {
    NSString *trimmed = [name stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet];
    return trimmed.length ? [trimmed substringToIndex:1].uppercaseString : @"?";
}

#pragma mark - faces and avatars

@implementation SGRLetterAvatar

- (CGSize)size { return _size.width > 0 ? _size : CGSizeMake(40, 40); }

- (UIImage *)image {
    CGSize size = self.size;
    UIGraphicsImageRenderer *renderer = [[UIGraphicsImageRenderer alloc] initWithSize:size];
    return [renderer imageWithActions:^(UIGraphicsImageRendererContext *context) {
        CGRect rect = CGRectMake(0, 0, size.width, size.height);
        [[UIColor colorWithWhite:1 alpha:0.18] setFill];
        [[UIBezierPath bezierPathWithOvalInRect:rect] fill];
        NSString *letter = sgAccountInitial(self.name);
        NSDictionary *attributes = @{ NSFontAttributeName: [UIFont systemFontOfSize:size.width * 0.44 weight:UIFontWeightSemibold],
                                      NSForegroundColorAttributeName: UIColor.whiteColor };
        CGSize text = [letter sizeWithAttributes:attributes];
        [letter drawAtPoint:CGPointMake((size.width - text.width) / 2, (size.height - text.height) / 2)
             withAttributes:attributes];
    }];
}

@end

@implementation SGRSavedFace
@end

@implementation SGRSavedFaceView
@end

@implementation SGRProfileAvatar {
    UIView *_face;
    UIImageView *_picture;
    UILabel *_letter;
    UIImageView *_source;
    UIColor *_letterColor;
    UIView *_disc;
    UILabel *_initial;
    UIView *_holder;
    UIImage *_fieldImage;
}

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (!self) return nil;
    _disc = [UIView new];
    _disc.backgroundColor = [UIColor colorWithWhite:1 alpha:0.12];
    _disc.layer.cornerRadius = 40;
    _disc.layer.masksToBounds = YES;
    _picture = [UIImageView new];
    _picture.contentMode = UIViewContentModeScaleAspectFill;
    _picture.layer.cornerRadius = 34;
    _picture.layer.masksToBounds = YES;
    _initial = sgAccountLabel(nil, [UIFont systemFontOfSize:28 weight:UIFontWeightSemibold], UIColor.whiteColor);
    _initial.textAlignment = NSTextAlignmentCenter;
    _letter = sgAccountLabel(nil, [UIFont systemFontOfSize:28 weight:UIFontWeightSemibold], UIColor.whiteColor);
    _letter.textAlignment = NSTextAlignmentCenter;
    _source = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"sparkles"]];
    _source.tintColor = [UIColor colorWithWhite:1 alpha:0.7];
    _face = [UIView new];
    [self addSubview:_disc];
    [self addSubview:_picture];
    [self addSubview:_initial];
    [self addSubview:_face];
    [self addSubview:_letter];
    [self addSubview:_source];
    return self;
}

- (BOOL)showsPicture { return _picture.image != nil; }
- (UIImage *)fieldImage { return _fieldImage; }

- (void)followPicture:(UIImage *)picture {
    if (picture) [self takePicture:picture];
}

- (void)takePicture:(UIImage *)picture {
    _picture.image = picture;
    _picture.hidden = picture == nil;
    _initial.hidden = picture != nil;
    _letter.hidden = picture != nil;
    [self setNeedsLayout];
}

- (void)showLetter:(NSString *)letter color:(UIColor *)color textColor:(UIColor *)textColor {
    _letterColor = color;
    _letter.text = letter;
    _letter.textColor = textColor ?: UIColor.whiteColor;
    _letter.backgroundColor = [color colorWithAlphaComponent:0.3];
    _initial.text = letter;
    [self setNeedsLayout];
}

- (void)rememberDisc:(UIView *)disc initial:(UILabel *)initial holder:(UIView *)holder {
    _disc = disc ?: _disc;
    _initial = initial ?: _initial;
    _holder = holder;
}

- (BOOL)rereadLetterIn:(UIView *)view {
    return _letter.superview != nil;
}

- (void)sgr_shown { }

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat side = MIN(CGRectGetWidth(self.bounds), CGRectGetHeight(self.bounds));
    _disc.frame = CGRectMake((CGRectGetWidth(self.bounds) - side) / 2, (CGRectGetHeight(self.bounds) - side) / 2, side, side);
    _disc.layer.cornerRadius = side / 2;
    CGRect inner = CGRectInset(_disc.frame, side * 0.08, side * 0.08);
    _picture.frame = inner;
    _picture.layer.cornerRadius = CGRectGetWidth(inner) / 2;
    _initial.frame = inner;
    _face.frame = inner;
    _letter.frame = inner;
    _letter.layer.cornerRadius = CGRectGetWidth(inner) / 2;
    _letter.layer.masksToBounds = YES;
    _source.frame = CGRectMake(CGRectGetMaxX(inner) - 16, CGRectGetMaxY(inner) - 16, 16, 16);
}

@end

@implementation SGRProfileCountLink {
    UIView *_label;
}

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (!self) return nil;
    _label = sgAccountLabel(@"0", [UIFont systemFontOfSize:13 weight:UIFontWeightMedium], UIColor.whiteColor);
    [self addSubview:_label];
    [self addTarget:self action:@selector(sgr_open) forControlEvents:UIControlEventTouchUpInside];
    return self;
}

- (UIView *)label { return _label; }
- (void)setLabel:(UIView *)label { _label = label; }
- (void)sgr_open { }
- (void)layoutSubviews { [super layoutSubviews]; _label.frame = self.bounds; }

@end

@implementation SGRProfileWeakView
@end

#pragma mark - social

@implementation SGRSocialPicture
@end

@implementation SGRSocialState
@end

@implementation SGRSocialCarousel
@end

@implementation SGRSocialRecord
@end

@implementation SGRSocialRows
@end

@implementation SGRSocialChatRow {
    UIView *_disc;
    UILabel *_name;
    UILabel *_sub;
    UILabel *_count;
    UIView *_mark;
    CGFloat _moreX;
    BOOL _last;
}

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (!self) return nil;
    _disc = [UIView new];
    _disc.backgroundColor = [UIColor colorWithWhite:1 alpha:0.16];
    _disc.layer.cornerRadius = 16;
    _name = sgAccountLabel(nil, [UIFont systemFontOfSize:14 weight:UIFontWeightSemibold], UIColor.whiteColor);
    _sub = sgAccountLabel(nil, [UIFont systemFontOfSize:12 weight:UIFontWeightRegular], [UIColor colorWithWhite:1 alpha:0.65]);
    _count = sgAccountLabel(nil, [UIFont systemFontOfSize:11 weight:UIFontWeightBold], UIColor.whiteColor);
    _count.textAlignment = NSTextAlignmentCenter;
    _mark = [UIView new];
    _mark.backgroundColor = [UIColor systemBlueColor];
    _mark.layer.cornerRadius = 4;
    for (UIView *view in @[ _disc, _name, _sub, _count, _mark ]) [self addSubview:view];
    return self;
}

- (void)readFrom:(id)source cell:(id)cell margin:(CGFloat)margin isNew:(BOOL)isNew {
    _moreX = margin;
    _name.text = [source isKindOfClass:NSDictionary.class] ? ((NSDictionary *)source)[@"name"] : [source description];
    _sub.text = [source isKindOfClass:NSDictionary.class] ? ((NSDictionary *)source)[@"line"] : nil;
    _count.text = [source isKindOfClass:NSDictionary.class] ? [((NSDictionary *)source)[@"count"] stringValue] : nil;
    _mark.hidden = !isNew;
    [self setNeedsLayout];
}

- (void)setLast:(BOOL)last { _last = last; [self setNeedsLayout]; }
- (BOOL)last { return _last; }

- (void)layoutSubviews {
    [super layoutSubviews];
    _disc.frame = CGRectMake(0, (CGRectGetHeight(self.bounds) - 32) / 2, 32, 32);
    _name.frame = CGRectMake(42, 6, CGRectGetWidth(self.bounds) - 42 - 30, 18);
    _sub.frame = CGRectMake(42, 24, CGRectGetWidth(self.bounds) - 42 - 30, 14);
    _count.frame = CGRectMake(CGRectGetWidth(self.bounds) - 26, (CGRectGetHeight(self.bounds) - 18) / 2, 18, 18);
    _mark.frame = CGRectMake(24, 4, 8, 8);
}

@end

@implementation SGRSocialFriend {
    UIView *_cell;
    NSInteger _kind;
    UIImageView *_badge;
    UIImageView *_plusGlyph;
}

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (!self) return nil;
    _cell = [UIView new];
    _cell.backgroundColor = [UIColor colorWithWhite:1 alpha:0.16];
    _cell.layer.cornerRadius = 24;
    _badge = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"circle.fill"]];
    _badge.tintColor = [UIColor systemGreenColor];
    _plusGlyph = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"plus"]];
    _plusGlyph.tintColor = UIColor.whiteColor;
    _plusGlyph.contentMode = UIViewContentModeCenter;
    [self addSubview:_cell];
    [self addSubview:_badge];
    [self addSubview:_plusGlyph];
    return self;
}

- (void)readFrom:(id)source kind:(NSInteger)kind {
    _kind = kind;
    _plusGlyph.hidden = kind != 0;
    _badge.hidden = kind == 0;
    [self setNeedsLayout];
}

- (UIView *)cell { return _cell; }
- (NSInteger)kind { return _kind; }
- (void)setPressed:(BOOL)pressed { self.alpha = pressed ? 0.7 : 1; }

- (void)layoutSubviews {
    [super layoutSubviews];
    _cell.frame = self.bounds;
    _badge.frame = CGRectMake(CGRectGetWidth(self.bounds) - 14, CGRectGetHeight(self.bounds) - 14, 14, 14);
    _plusGlyph.frame = self.bounds;
}

@end

@implementation SGRSocialMessages {
    UILabel *_title;
    UIView *_action;
    UILabel *_actionText;
    UIImageView *_composeGlyph;
    SGRDrawerCard *_chatCard;
    UIView *_masked;
    BOOL _translucent;
}

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (!self) return nil;
    _title = sgAccountLabel(@"Messages", [UIFont systemFontOfSize:15 weight:UIFontWeightBold], UIColor.whiteColor);
    _action = [UIView new];
    _actionText = sgAccountLabel(@"See all", [UIFont systemFontOfSize:12 weight:UIFontWeightMedium], [UIColor colorWithWhite:1 alpha:0.65]);
    _composeGlyph = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"square.and.pencil"]];
    _composeGlyph.tintColor = UIColor.whiteColor;
    _chatCard = [SGRDrawerCard new];
    _masked = [UIView new];
    _masked.backgroundColor = [UIColor colorWithWhite:0 alpha:0.35];
    for (UIView *view in @[ _title, _action, _composeGlyph, _chatCard, _masked ]) [self addSubview:view];
    [_action addSubview:_actionText];
    return self;
}

- (void)setMasked:(UIView *)masked { _masked = masked; }
- (UIView *)masked { return _masked; }

- (void)setTranslucent:(BOOL)translucent {
    _translucent = translucent;
    _chatCard.translucent = translucent;
    self.backgroundColor = translucent ? [UIColor colorWithWhite:0 alpha:0.25] : UIColor.clearColor;
}

- (BOOL)translucent { return _translucent; }
- (BOOL)isTranslucent { return _translucent; }

- (void)takeOff { [self removeFromSuperview]; }

- (BOOL)layoutOver:(UIView *)host margin:(CGFloat)margin cardWidth:(CGFloat)cardWidth {
    if (!host) return NO;
    [host addSubview:self];
    CGFloat width = MIN(cardWidth, CGRectGetWidth(host.bounds) - margin * 2);
    CGFloat height = 220;
    self.frame = CGRectMake(margin, CGRectGetHeight(host.bounds) - height - margin, width, height);
    self.layer.cornerRadius = 20;
    self.layer.masksToBounds = YES;
    self.backgroundColor = [UIColor colorWithWhite:0.1 alpha:0.96];
    _title.frame = CGRectMake(16, 14, width - 120, 20);
    _actionText.frame = CGRectMake(0, 0, 44, 18);
    _action.frame = CGRectMake(width - 60, 14, 44, 18);
    _composeGlyph.frame = CGRectMake(width - 16 - 18, 14, 18, 18);
    _chatCard.frame = CGRectMake(8, 44, width - 16, height - 52);
    _masked.frame = self.bounds;
    return YES;
}

@end

#pragma mark - the drawer

@implementation SGRDrawerCard {
    BOOL _translucent;
}

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (!self) return nil;
    self.backgroundColor = [UIColor colorWithWhite:1 alpha:0.08];
    self.layer.cornerRadius = 18;
    return self;
}

- (void)setTranslucent:(BOOL)translucent {
    _translucent = translucent;
    self.backgroundColor = translucent ? [UIColor colorWithWhite:0 alpha:0.2] : [UIColor colorWithWhite:1 alpha:0.08];
}

- (BOOL)isTranslucent { return _translucent; }

- (UIView *)hitTest:(CGPoint)point withEvent:(UIEvent *)event {
    UIView *hit = [super hitTest:point withEvent:event];
    return hit == self && self.isTranslucent ? nil : hit;
}

@end

@implementation SGRDrawerHeader {
    UILabel *_subtitleLabel;
    UIView *_avatar;
    UILabel *_nameLabel;
    UIImageView *_chevron;
    NSString *_name;
    NSString *_subtitle;
}

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (!self) return nil;
    _avatar = [UIView new];
    _avatar.backgroundColor = [UIColor colorWithWhite:1 alpha:0.16];
    _avatar.layer.cornerRadius = 26;
    _nameLabel = sgAccountLabel(nil, [UIFont systemFontOfSize:17 weight:UIFontWeightSemibold], UIColor.whiteColor);
    _subtitleLabel = sgAccountLabel(nil, [UIFont systemFontOfSize:12 weight:UIFontWeightRegular], [UIColor colorWithWhite:1 alpha:0.6]);
    _chevron = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"chevron.right"]];
    _chevron.tintColor = [UIColor colorWithWhite:1 alpha:0.4];
    [self addSubview:_avatar];
    [self addSubview:_nameLabel];
    [self addSubview:_subtitleLabel];
    [self addSubview:_chevron];
    return self;
}

- (void)setAvatar:(UIView *)avatar { _avatar = avatar ?: _avatar; [self addSubview:_avatar]; [self setNeedsLayout]; }
- (UIView *)avatar { return _avatar; }
- (void)setName:(NSString *)name { _name = [name copy]; _nameLabel.text = name; }
- (NSString *)name { return _name; }
- (void)setSubtitle:(NSString *)subtitle { _subtitle = [subtitle copy]; _subtitleLabel.text = subtitle; }
- (NSString *)subtitle { return _subtitle; }
- (UIView *)chevron { return _chevron; }

- (UIView *)hitTest:(CGPoint)point withEvent:(UIEvent *)event {
    UIView *hit = [super hitTest:point withEvent:event];
    return hit ?: (CGRectContainsPoint(self.bounds, point) ? self : nil);
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat height = CGRectGetHeight(self.bounds);
    _avatar.frame = CGRectMake(0, (height - 52) / 2, 52, 52);
    _nameLabel.frame = CGRectMake(64, height / 2 - 20, CGRectGetWidth(self.bounds) - 64 - 24, 22);
    _subtitleLabel.frame = CGRectMake(64, height / 2 + 2, CGRectGetWidth(self.bounds) - 64 - 24, 16);
    _chevron.frame = CGRectMake(CGRectGetWidth(self.bounds) - 20, (height - 16) / 2, 12, 16);
}

@end

@implementation SGRDrawerInfo
@end

@implementation SGRDrawerProfile {
    UIImageView *_picture;
    UILabel *_nameLabel;
    UILabel *_subtitleLabel;
    UIView *_avatar;
    NSString *_name;
    NSString *_subtitle;
}

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (!self) return nil;
    _avatar = [UIView new];
    _avatar.backgroundColor = [UIColor colorWithWhite:1 alpha:0.16];
    _avatar.layer.cornerRadius = 28;
    _picture = [UIImageView new];
    _picture.contentMode = UIViewContentModeScaleAspectFill;
    _picture.layer.cornerRadius = 28;
    _picture.layer.masksToBounds = YES;
    _nameLabel = sgAccountLabel(nil, [UIFont systemFontOfSize:18 weight:UIFontWeightSemibold], UIColor.whiteColor);
    _subtitleLabel = sgAccountLabel(nil, [UIFont systemFontOfSize:12 weight:UIFontWeightRegular], [UIColor colorWithWhite:1 alpha:0.6]);
    [self addSubview:_avatar];
    [self addSubview:_picture];
    [self addSubview:_nameLabel];
    [self addSubview:_subtitleLabel];
    return self;
}

- (void)setAvatar:(UIView *)avatar { _avatar = avatar ?: _avatar; [self addSubview:_avatar]; [self setNeedsLayout]; }
- (UIView *)avatar { return _avatar; }
- (void)setName:(NSString *)name { _name = [name copy]; _nameLabel.text = name; }
- (NSString *)name { return _name; }
- (void)setSubtitle:(NSString *)subtitle { _subtitle = [subtitle copy]; _subtitleLabel.text = subtitle; }
- (NSString *)subtitle { return _subtitle; }

- (void)layoutSubviews {
    [super layoutSubviews];
    _avatar.frame = CGRectMake(0, 0, 56, 56);
    _picture.frame = _avatar.frame;
    _nameLabel.frame = CGRectMake(68, 4, CGRectGetWidth(self.bounds) - 68, 24);
    _subtitleLabel.frame = CGRectMake(68, 30, CGRectGetWidth(self.bounds) - 68, 16);
}

@end

@implementation SGRDrawerRow {
    UIView *_highlight;
    UIView *_pillView;
    UIView *_dotView;
    UIImageView *_chevron;
    UILabel *_titleLabel;
    UILabel *_pillLabel;
    UIImageView *_iconView;
    BOOL _iconRound;
    UIImage *_icon;
    UIColor *_pillFill;
    UIColor *_pillText;
    UIColor *_dot;
    CGFloat _iconSide;
    BOOL _live;
    BOOL _last;
    BOOL _pressed;
    NSString *_title;
    NSString *_pill;
}

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (!self) return nil;
    _highlight = [UIView new];
    _highlight.backgroundColor = [UIColor colorWithWhite:1 alpha:0.08];
    _highlight.layer.cornerRadius = 12;
    _highlight.hidden = YES;
    _iconView = [UIImageView new];
    _iconView.contentMode = UIViewContentModeScaleAspectFit;
    _titleLabel = sgAccountLabel(nil, [UIFont systemFontOfSize:15 weight:UIFontWeightMedium], UIColor.whiteColor);
    _pillLabel = sgAccountLabel(nil, [UIFont systemFontOfSize:11 weight:UIFontWeightSemibold], UIColor.whiteColor);
    _pillLabel.textAlignment = NSTextAlignmentCenter;
    _pillView = [UIView new];
    _pillView.layer.cornerRadius = 9;
    _dotView = [UIView new];
    _dotView.layer.cornerRadius = 4;
    _chevron = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"chevron.right"]];
    _chevron.tintColor = [UIColor colorWithWhite:1 alpha:0.35];
    for (UIView *view in @[ _highlight, _iconView, _titleLabel, _pillView, _pillLabel, _dotView, _chevron ]) [self addSubview:view];
    _iconSide = 20;
    return self;
}

- (void)setLive:(BOOL)live { _live = live; _dotView.hidden = !live; }
- (BOOL)isLive { return _live; }
- (void)setLast:(BOOL)last { _last = last; [self setNeedsLayout]; }
- (BOOL)isLast { return _last; }
- (BOOL)isPressed { return _pressed; }

- (void)setTitle:(NSString *)title { _title = [title copy]; _titleLabel.text = title; }
- (NSString *)title { return _title; }
- (void)setIcon:(UIImage *)icon { _icon = icon; _iconView.image = icon; }
- (UIImage *)icon { return _icon; }
- (void)setIconSide:(CGFloat)side { _iconSide = side; [self setNeedsLayout]; }
- (CGFloat)iconSide { return _iconSide; }
- (void)setIconRound:(BOOL)round { _iconRound = round; _iconView.layer.cornerRadius = round ? _iconSide / 2 : 0; _iconView.layer.masksToBounds = round; }
- (BOOL)iconRound { return _iconRound; }
- (void)setPill:(NSString *)pill { _pill = [pill copy]; _pillLabel.text = pill; _pillView.hidden = _pillLabel.hidden = pill.length == 0; [self setNeedsLayout]; }
- (NSString *)pill { return _pill; }
- (void)setPillFill:(UIColor *)fill { _pillFill = fill; _pillView.backgroundColor = fill; }
- (UIColor *)pillFill { return _pillFill; }
- (void)setPillText:(UIColor *)text { _pillText = text; _pillLabel.textColor = text; }
- (UIColor *)pillText { return _pillText; }
- (void)setDot:(UIColor *)dot { _dot = dot; _dotView.backgroundColor = dot; _dotView.hidden = dot == nil; }
- (UIColor *)dot { return _dot; }

- (void)show:(BOOL)shown { self.hidden = !shown; }
- (void)setPressed:(BOOL)pressed { _pressed = pressed; _highlight.hidden = !pressed; }
- (void)setHighlighted:(BOOL)highlighted { [super setHighlighted:highlighted]; [self setPressed:highlighted]; }

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat height = CGRectGetHeight(self.bounds);
    CGFloat width = CGRectGetWidth(self.bounds);
    _highlight.frame = self.bounds;
    _iconView.frame = CGRectMake(14, (height - _iconSide) / 2, _iconSide, _iconSide);
    CGFloat x = CGRectGetMaxX(_iconView.frame) + 12;
    CGFloat pillWidth = _pill.length ? [_pill sizeWithAttributes:@{ NSFontAttributeName: [UIFont systemFontOfSize:11 weight:UIFontWeightSemibold] }].width + 14 : 0;
    _titleLabel.frame = CGRectMake(x, 0, width - x - pillWidth - 34, height);
    _pillView.frame = CGRectMake(width - pillWidth - 30, (height - 18) / 2, pillWidth, 18);
    _pillLabel.frame = _pillView.frame;
    _dotView.frame = CGRectMake(width - 24, (height - 8) / 2, 8, 8);
    _chevron.frame = CGRectMake(width - 18, (height - 16) / 2, 8, 16);
    _chevron.hidden = _last;
}

@end

@implementation SGRDrawerSaved
@end

@implementation SGRDrawerSlot
@end

@implementation SGRDrawerLook {
    SGRDrawerHeader *_header;
    NSArray<SGRDrawerRow *> *_rows;
    NSDictionary *_profile;
    BOOL _canAdd;
    SGRSocialMessages *_messages;
    SGRDrawerCard *_exploreCard;
}

- (instancetype)initWithList:(UITableView *)list {
    self = [super init];
    if (!self) return nil;
    _list = list;
    _list.dataSource = (id<UITableViewDataSource>)self;
    _list.delegate = (id<UITableViewDelegate>)self;
    _list.separatorStyle = UITableViewCellSeparatorStyleNone;
    _list.backgroundColor = UIColor.clearColor;
    _list.rowHeight = 52;
    _header = [[SGRDrawerHeader alloc] initWithFrame:CGRectMake(0, 0, 320, 64)];
    [self readProfile:SGHubSavedProfile() canAdd:YES];
    [self makeRows];
    return self;
}

- (SGRDrawerHeader *)drawer { return _header; }

- (void)makeRows {
    NSArray<NSDictionary *> *infos = @[
        @{ @"title": @"Your account", @"icon": @"person.crop.circle" },
        @{ @"title": @"Chroma Hub", @"icon": @"square.grid.2x2", @"pill": @"Plus" },
        @{ @"title": @"Looks", @"icon": @"sparkles" },
        @{ @"title": @"Settings", @"icon": @"gearshape" },
        @{ @"title": @"About", @"icon": @"info.circle" },
    ];
    NSMutableArray *rows = [NSMutableArray array];
    for (NSDictionary *info in infos) {
        SGRDrawerRow *row = [[SGRDrawerRow alloc] initWithFrame:CGRectMake(0, 0, 320, 52)];
        row.title = info[@"title"];
        row.icon = [UIImage systemImageNamed:info[@"icon"]];
        row.pill = info[@"pill"];
        row.pillFill = [UIColor colorWithWhite:1 alpha:0.16];
        row.pillText = UIColor.whiteColor;
        row.last = info == infos.lastObject;
        [row addTarget:self action:@selector(rowTapped:) forControlEvents:UIControlEventTouchUpInside];
        [rows addObject:row];
    }
    _rows = rows;
}

- (void)ensureViewsIn:(UIView *)host {
    if (!host) return;
    if (!_header.superview) [host addSubview:_header];
    if (!_messages) {
        _messages = [[SGRSocialMessages alloc] initWithFrame:CGRectZero];
        _messages.translucent = YES;
    }
}

- (BOOL)readProfile:(NSDictionary *)profile canAdd:(BOOL)canAdd {
    _profile = profile;
    _canAdd = canAdd;
    NSString *name = profile[@"name"] ?: @"You";
    _header.name = name;
    _header.subtitle = profile[@"subtitle"] ?: (canAdd ? @"On this iPhone" : @"Signed out");
    return profile.count > 0;
}

- (void)noteRead:(BOOL)read canAdd:(BOOL)canAdd {
    _header.subtitle = read ? (_canAdd ? @"On this iPhone" : @"Saved") : (canAdd ? @"Signed out" : @"No account");
}

- (void)refresh {
    [self readProfile:SGHubSavedProfile() canAdd:YES];
    [_list reloadData];
}

- (void)drawList:(UIView *)list cardWidth:(CGFloat)cardWidth {
    [_list reloadData];
    CGFloat width = cardWidth > 0 ? cardWidth : CGRectGetWidth(_list.bounds);
    _header.frame = CGRectMake(0, 0, width, 64);
}

- (void)lay:(UIView *)view root:(UIView *)root header:(UIView *)header {
    if (!view || !root) return;
    header.frame = CGRectMake(0, 0, CGRectGetWidth(root.bounds), 64);
}

- (void)placeHeader:(UIView *)header profile:(id)profile slot:(SGRDrawerSlot *)slot top:(CGFloat)top height:(CGFloat)height width:(CGFloat)width suspended:(BOOL)suspended {
    header.frame = CGRectMake(0, top, width, height);
}

- (void)placeList:(UIView *)list top:(CGFloat)top suspended:(BOOL)suspended {
    list.frame = CGRectMake(CGRectGetMinX(list.frame), top, CGRectGetWidth(list.frame), CGRectGetHeight(list.frame) - top);
}

- (void)conceal:(UIView *)view on:(BOOL)on { view.alpha = on ? 0 : 1; }

- (BOOL)foreignOverlayIn:(UIView *)host header:(UIView *)header { return NO; }

- (void)giveUp { }
- (void)takeOff { [_messages takeOff]; }
- (void)schedule { }
- (void)startTimer { }

- (void)close {
    UIViewController *owner = self.list.window.rootViewController;
    if (owner.presentedViewController) [owner dismissViewControllerAnimated:YES completion:nil];
    else [owner.navigationController popViewControllerAnimated:YES];
}

- (void)openChroma {
    NSURL *url = [NSURL URLWithString:SGHubSiteURL];
    if (url) [UIApplication.sharedApplication openURL:url options:@{} completionHandler:nil];
}

- (void)addAccount {
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"Add account"
                                                                   message:@"spour keeps one account on this iPhone; the drawer has no server to sign another in with yet."
                                                            preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"OK" style:UIAlertActionStyleCancel handler:nil]];
    UIViewController *owner = self.list.window.rootViewController;
    [owner presentViewController:alert animated:YES completion:nil];
}

- (void)rowTapped:(SGRDrawerRow *)row {
    NSInteger index = [_rows indexOfObject:row];
    if (index == 1) {
        UIResponder *responder = self.list.nextResponder;
        while (responder && ![responder isKindOfClass:UIViewController.class]) responder = responder.nextResponder;
        if (responder) SGShowPage((UIViewController *)responder, [SGHubPageController new]);
        return;
    }
    if (index == 2) {
        UIResponder *responder = self.list.nextResponder;
        while (responder && ![responder isKindOfClass:UIViewController.class]) responder = responder.nextResponder;
        if (responder) SGShowPage((UIViewController *)responder, [SGHubLooksBrowse new]);
        return;
    }
    if (index == 3) {
        UIResponder *responder = self.list.nextResponder;
        while (responder && ![responder isKindOfClass:UIViewController.class]) responder = responder.nextResponder;
        if (responder) SGShowPage((UIViewController *)responder, [SGRDrawerAboutPage new]);
        return;
    }
    if (index == 4) { [self openChroma]; return; }
    if (index == 0) {
        UIResponder *responder = self.list.nextResponder;
        while (responder && ![responder isKindOfClass:UIViewController.class]) responder = responder.nextResponder;
        if (responder) SGShowPage((UIViewController *)responder, [SGRDrawerAccountPage new]);
    }
}

#pragma mark the list

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section { return _rows.count; }

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    static NSString *identifier = @"drawer";
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:identifier];
    if (!cell) {
        cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:identifier];
        cell.backgroundColor = UIColor.clearColor;
        cell.selectionStyle = UITableViewCellSelectionStyleNone;
    }
    SGRDrawerRow *row = _rows[indexPath.row];
    row.frame = CGRectMake(0, 0, CGRectGetWidth(tableView.bounds), 52);
    [cell.contentView addSubview:row];
    return cell;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    [self rowTapped:_rows[indexPath.row]];
}

@end

#pragma mark - pages

@interface SGRDrawerPage : UIViewController
@end

@implementation SGRDrawerPage {
    UITableView *_list;
    SGRDrawerLook *_look;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"Account";
    self.view.backgroundColor = [UIColor colorWithWhite:0.08 alpha:1];
    self.overrideUserInterfaceStyle = UIUserInterfaceStyleDark;
    _list = [[UITableView alloc] initWithFrame:self.view.bounds style:UITableViewStylePlain];
    _list.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    _list.contentInset = UIEdgeInsetsMake(84, 0, 24, 0);
    [self.view addSubview:_list];
    _look = [[SGRDrawerLook alloc] initWithList:_list];
    [_look ensureViewsIn:self.view];
    [_look drawList:_list cardWidth:CGRectGetWidth(self.view.bounds)];
    self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemClose
                                                                                          target:self action:@selector(close)];
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    _look.drawer.frame = CGRectMake(16, 8, CGRectGetWidth(self.view.bounds) - 32, 64);
}

- (void)close { [self dismissViewControllerAnimated:YES completion:nil]; }

@end

@implementation SGRDrawerAboutPage

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"About";
    self.view.backgroundColor = [UIColor colorWithWhite:0.08 alpha:1];
    self.overrideUserInterfaceStyle = UIUserInterfaceStyleDark;
    UITextView *text = [[UITextView alloc] initWithFrame:CGRectInset(self.view.bounds, 16, 16)];
    text.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    text.editable = NO;
    text.backgroundColor = UIColor.clearColor;
    text.textColor = UIColor.whiteColor;
    text.font = [UIFont preferredFontForTextStyle:UIFontTextStyleBody];
    text.text = [NSString stringWithFormat:@"Spour\n\nA community Hub, local to this iPhone while there is no service.\n\n%@\n%@", SGHubSiteURL, SGHubReleaseNotes().firstObject];
    [self.view addSubview:text];
}

@end

@implementation SGRDrawerAccountPage

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"Your account";
    self.view.backgroundColor = [UIColor colorWithWhite:0.08 alpha:1];
    self.overrideUserInterfaceStyle = UIUserInterfaceStyleDark;
    NSDictionary *profile = SGHubSavedProfile();
    UILabel *label = sgAccountLabel(profile[@"name"] ?: @"No account saved", [UIFont preferredFontForTextStyle:UIFontTextStyleTitle3], UIColor.whiteColor);
    label.frame = CGRectMake(20, 24, CGRectGetWidth(self.view.bounds) - 40, 32);
    UILabel *line = sgAccountLabel(profile[@"subtitle"] ?: @"Saved on this iPhone, under spotifyglass.account.profile.", [UIFont preferredFontForTextStyle:UIFontTextStyleFootnote], [UIColor colorWithWhite:1 alpha:0.6]);
    line.numberOfLines = 0;
    line.frame = CGRectMake(20, 62, CGRectGetWidth(self.view.bounds) - 40, 60);
    [self.view addSubview:label];
    [self.view addSubview:line];
}

@end

void SGRDrawerOpen(UIView *source) {
    if (!source) return;
    UIResponder *responder = source.nextResponder;
    while (responder && ![responder isKindOfClass:UIViewController.class]) responder = responder.nextResponder;
    UIViewController *owner = (UIViewController *)responder;
    if (!owner) return;
    UINavigationController *nav = [[UINavigationController alloc] initWithRootViewController:[SGRDrawerPage new]];
    nav.modalPresentationStyle = UIModalPresentationPageSheet;
    [owner presentViewController:nav animated:YES completion:nil];
}
