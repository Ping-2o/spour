// Artist redesign: About as a sheet of the redesign's own -- the photo blurred behind the page's
// colour, the name, the monthly listeners when they are asked to live here (listenersInAbout), and the
// biography with its links opening in the browser.
//
// The biography is Spotify's own card in the Music list (CreatorBiographyCard), so the sheet opens
// from a small button the redesign puts on that card, and reads what the card is showing: its longest
// label is the text. The name and the listeners come from the header's concealed labels, the photo
// from its artwork, as the header reads them (ArtistHeader.x).
#import "Core/SGCore.h"
#import "Settings/SGPageStyle.h"
#import "Redesigned/Kit/SGRKit.h"
#import "Artist.h"

static const CGFloat kBackdrop = 260, kDissolve = 90, kSide = 24, kClose = 32, kTop = 24, kGap = 10;

#pragma mark - Spotify's views

static NSString *trimmed(NSString *text) {
    NSString *clean = [text stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    return clean.length ? clean : nil;
}

static NSString *firstText(UIView *root) {
    __block NSString *found = nil;
    SGForEachView(root, ^(UIView *v) {
        if (found || ![v isKindOfClass:UILabel.class]) return;
        found = trimmed(((UILabel *)v).text);
    });
    return found;
}

// The biography is the card's longest label: the name and the heading around it are short.
static NSString *bioIn(UIView *card) {
    __block NSString *longest = nil;
    SGForEachView(card, ^(UIView *v) {
        if (![v isKindOfClass:UILabel.class]) return;
        NSString *text = trimmed(((UILabel *)v).text);
        if (text.length > longest.length) longest = text;
    });
    return longest;
}

static UIImage *photoIn(UIView *page) {
    UIView *artwork = SGRFindByIdentifier(page, @"Components.Header.UI.ArtworkImage", NULL);
    if (!artwork) return nil;
    __block UIImage *found = nil;
    SGForEachView(artwork, ^(UIView *v) {
        if (!found && [v isKindOfClass:UIImageView.class]) found = ((UIImageView *)v).image;
    });
    return found;
}

#pragma mark - the sheet

@interface SGRArtistAboutSheet : UIViewController <UITextViewDelegate>
- (instancetype)initWithArtist:(NSString *)artist listeners:(NSString *)listeners image:(UIImage *)image
                        field:(UIColor *)field accent:(UIColor *)accent bio:(NSString *)bio;
@end

@implementation SGRArtistAboutSheet {
    NSString *_artist, *_listeners, *_bio;
    UIImage *_image;
    UIColor *_field, *_accent;
    UIScrollView *_scroll;
    UIStackView *_stack;
    UILabel *_name, *_listenersLabel, *_heading;
    UITextView *_text;
    UIButton *_close;
    UIImageView *_backdrop;
    UIView *_shade;
    CAGradientLayer *_dissolve;
}

- (instancetype)initWithArtist:(NSString *)artist listeners:(NSString *)listeners image:(UIImage *)image
                        field:(UIColor *)field accent:(UIColor *)accent bio:(NSString *)bio {
    if (!(self = [super initWithNibName:nil bundle:nil])) return nil;
    _artist = [artist copy];
    _listeners = [listeners copy];
    _bio = [bio copy];
    _image = image;
    _field = field ?: SGRNeutralField();
    _accent = accent ?: SGRAccent();
    self.overrideUserInterfaceStyle = UIUserInterfaceStyleDark;
    self.modalPresentationStyle = UIModalPresentationPageSheet;
    UISheetPresentationController *sheet = self.sheetPresentationController;
    sheet.detents = @[UISheetPresentationControllerDetent.mediumDetent, UISheetPresentationControllerDetent.largeDetent];
    sheet.prefersGrabberVisible = YES;
    sheet.prefersScrollingExpandsWhenScrolledToEdge = YES;
    return self;
}

- (UILabel *)labelWithFont:(UIFont *)font color:(UIColor *)color {
    UILabel *label = [UILabel new];
    label.numberOfLines = 0;
    label.font = font;
    label.textColor = color;
    label.adjustsFontForContentSizeCategory = YES;
    return label;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = _field;

    _backdrop = [[UIImageView alloc] initWithImage:_image];
    _backdrop.contentMode = UIViewContentModeScaleAspectFill;
    _backdrop.clipsToBounds = YES;
    [self.view addSubview:_backdrop];

    _shade = [UIView new];
    _shade.backgroundColor = [_field colorWithAlphaComponent:0.35];
    [_backdrop addSubview:_shade];

    _dissolve = [CAGradientLayer layer];
    _dissolve.colors = @[(id)[_field colorWithAlphaComponent:0].CGColor, (id)_field.CGColor];
    _dissolve.locations = @[@0, @1];
    [self.view.layer addSublayer:_dissolve];

    _scroll = [[UIScrollView alloc] initWithFrame:self.view.bounds];
    _scroll.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    _scroll.alwaysBounceVertical = YES;
    _scroll.contentInsetAdjustmentBehavior = UIScrollViewContentInsetAdjustmentNever;
    [self.view addSubview:_scroll];

    _stack = [[UIStackView alloc] initWithFrame:CGRectZero];
    _stack.axis = UILayoutConstraintAxisVertical;
    _stack.alignment = UIStackViewAlignmentFill;
    _stack.spacing = kGap;
    [_scroll addSubview:_stack];

    _heading = [self labelWithFont:SGRFont(UIFontTextStyleCaption1, UIFontWeightSemibold, UIContentSizeCategoryLarge) color:SGRTertiary()];
    _heading.text = @"ABOUT";
    _name = [self labelWithFont:SGRFont(UIFontTextStyleLargeTitle, UIFontWeightBold, UIContentSizeCategoryAccessibilityMedium) color:SGRPrimary()];
    _name.text = _artist;
    _listenersLabel = [self labelWithFont:SGRFont(UIFontTextStyleSubheadline, UIFontWeightRegular, UIContentSizeCategoryExtraLarge) color:SGRSecondary()];
    _listenersLabel.text = SGFlag(SGRKeyArtistListenersInAbout, NO) ? _listeners : nil;

    _text = [[UITextView alloc] initWithFrame:CGRectZero];
    _text.backgroundColor = UIColor.clearColor;
    _text.editable = NO;
    _text.scrollEnabled = NO;
    _text.selectable = YES;
    _text.textContainerInset = UIEdgeInsetsZero;
    _text.textContainer.lineFragmentPadding = 0;
    _text.textColor = SGRSecondary();
    _text.font = SGRFont(UIFontTextStyleBody, UIFontWeightRegular, UIContentSizeCategoryAccessibilityLarge);
    _text.dataDetectorTypes = UIDataDetectorTypeLink;
    _text.delegate = self;
    _text.text = _bio.length ? _bio : @"No biography yet.";

    for (UIView *part in @[_heading, _name, _listenersLabel, _text]) [_stack addArrangedSubview:part];

    _close = [UIButton buttonWithType:UIButtonTypeSystem];
    [_close setImage:[UIImage systemImageNamed:@"xmark"] forState:UIControlStateNormal];
    _close.tintColor = SGRPrimary();
    _close.backgroundColor = [SGRPrimary() colorWithAlphaComponent:0.16];
    _close.layer.cornerRadius = kClose / 2;
    [_close addTarget:self action:@selector(sgr_close) forControlEvents:UIControlEventTouchUpInside];
    [self.view addSubview:_close];

    // The biography's links are the only touches in the text, so a tap elsewhere does nothing.
    _text.textContainerInset = UIEdgeInsetsMake(0, 0, 40, 0);
}

- (void)sgr_close {
    [self dismissViewControllerAnimated:YES completion:nil];
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    CGRect bounds = self.view.bounds;
    _backdrop.frame = CGRectMake(0, 0, bounds.size.width, kBackdrop);
    _shade.frame = _backdrop.bounds;
    _dissolve.frame = CGRectMake(0, kBackdrop - kDissolve, bounds.size.width, kDissolve);
    _close.frame = CGRectMake(bounds.size.width - kSide - kClose, kTop, kClose, kClose);

    CGFloat width = bounds.size.width - kSide * 2;
    CGFloat top = kBackdrop - kDissolve / 2;
    CGSize wanted = [_stack systemLayoutSizeFittingSize:CGSizeMake(width, 0)
                             withHorizontalFittingPriority:UILayoutPriorityRequired
                                   verticalFittingPriority:UILayoutPriorityFittingSizeLevel];
    _stack.frame = CGRectMake(kSide, top, width, wanted.height);
    _scroll.contentSize = CGSizeMake(bounds.size.width, CGRectGetMaxY(_stack.frame) + 40);
}

#pragma mark - links

- (BOOL)textView:(UITextView *)textView shouldInteractWithURL:(NSURL *)URL inRange:(NSRange)range interaction:(UITextItemInteraction)interaction {
    [UIApplication.sharedApplication openURL:URL options:@{} completionHandler:nil];
    return NO;
}

@end

#pragma mark - the card's button

static char kButtonKey, kCardKey, kCardFallbackKey, kTitleKey, kMetaKey;

// The biography card: CreatorPageImpl's own element identifier, or the card's view.
static UIView *cardIn(UIView *root) {
    return SGRFindByIdentifier(root, @"element-Creator-Biography-*", &kCardKey)
        ?: SGRFindByIdentifier(root, @"CreatorBiographyCard*", &kCardFallbackKey);
}

static UIView *pageOf(UIView *view) {
    return SGRArtistPageOf(view);
}

// The page's About, with its biography when its card is there: from the card's button, and from a tap
// on the photo (SGRArtistPeekTap, ArtistHeader.x).
void SGRArtistShowAbout(UIView *view) {
    UIView *page = SGRArtistPageOf(view);
    if (!page) return;
    UIView *card = cardIn(page);
    NSString *name = firstText(SGRFindByIdentifier(page, @"Encore.AdaptiveTitle", &kTitleKey));
    NSString *listeners = firstText(SGRFindByIdentifier(page, @"Components.Header.UI.Metadata", &kMetaKey));
    SGRArtistAboutSheet *sheet = [[SGRArtistAboutSheet alloc] initWithArtist:name
                                                                  listeners:listeners
                                                                      image:photoIn(page)
                                                                      field:SGRArtistFieldColor(page)
                                                                     accent:SGRAccent()
                                                                        bio:card ? bioIn(card) : nil];
    [SGTopController() presentViewController:sheet animated:YES completion:nil];
}

%hook _TtC12Element_List18CollectionViewCell
- (void)layoutSubviews {
    %orig;
    UICollectionViewCell *cell = (UICollectionViewCell *)self;
    UIView *page = pageOf(cell);
    UIView *card = page ? cardIn(cell) : nil;
    UIButton *button = objc_getAssociatedObject(cell, &kButtonKey);
    if (!card || CGRectGetHeight(card.bounds) < 1) {
        if (button) button.hidden = YES;
        return;
    }
    if (!button) {
        button = [UIButton buttonWithType:UIButtonTypeSystem];
        [button setImage:[UIImage systemImageNamed:@"info.circle"] forState:UIControlStateNormal];
        button.tintColor = SGRSecondary();
        button.backgroundColor = [SGRPrimary() colorWithAlphaComponent:0.12];
        button.layer.cornerRadius = 14;
        __weak UICollectionViewCell *weakCell = cell;
        [button addAction:[UIAction actionWithHandler:^(__kindof UIAction *action) {
            UICollectionViewCell *current = weakCell;
            if (current) SGRArtistShowAbout(current);
        }] forControlEvents:UIControlEventTouchUpInside];
        objc_setAssociatedObject(cell, &kButtonKey, button, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        [cell.contentView addSubview:button];
    }
    button.hidden = NO;
    CGRect frame = [card convertRect:card.bounds toView:cell.contentView];
    button.frame = CGRectMake(CGRectGetMaxX(frame) - 28 - 8, CGRectGetMinY(frame) + 8, 28, 28);
}
%end

%ctor {
    if (!SGRedesignedUI()) return;
    %init;
    SGRequireClasses(@[@"_TtC12Element_List18CollectionViewCell"]);
}
