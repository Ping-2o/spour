// Album redesign: the editors' notes and their sheet (AlbumNotes.h).
#import "AlbumNotes.h"
#import "AlbumParts.h"
#import "Core/SGCore.h"
#import "Redesigned/Kit/SGRKit.h"
#import "Settings/SGPageStyle.h"

// Three lines in the page, as the Music app caps them; the sheet has all of it.
static const NSUInteger kPreviewLines = 3;
static const CGFloat kNotePad = 4;

@implementation SGRAlbumNotes {
    UILabel *_label;
    NSString *_album;
    NSString *_artist;
    NSString *_note;
    BOOL _full;
}

- (instancetype)initWithAlbum:(NSString *)album artist:(NSString *)artist blurb:(NSString *)blurb full:(BOOL)full {
    if (!(self = [super initWithFrame:CGRectZero])) return nil;
    _album = [album copy];
    _artist = [artist copy];
    // The page may hand over the whole description with line breaks and spaces around it.
    _note = [blurb stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    _full = full;
    _tint = SGRSecondary();

    self.accessibilityTraits = UIAccessibilityTraitButton;
    _label = [[UILabel alloc] initWithFrame:CGRectZero];
    _label.numberOfLines = full ? 0 : kPreviewLines;
    _label.lineBreakMode = NSLineBreakByTruncatingTail;
    _label.font = [UIFont italicSystemFontOfSize:14];
    _label.textColor = _tint;
    _label.userInteractionEnabled = NO;
    [self addSubview:_label];
    [self addTarget:self action:@selector(openNote) forControlEvents:UIControlEventTouchUpInside];

    self.hidden = _note.length == 0;
    return self;
}

- (void)setTint:(UIColor *)tint {
    _tint = [tint copy] ?: SGRSecondary();
    _label.textColor = _tint;
}

- (NSString *)note {
    return _note ?: @"";
}

// The text cut where the cap falls, so the last line ends in an ellipsis of the label's own making and
// the height is exactly the lines that are drawn.
- (NSAttributedString *)previewAtWidth:(CGFloat)width lines:(NSUInteger *)lines {
    NSMutableParagraphStyle *style = [NSMutableParagraphStyle new];
    style.lineBreakMode = _full ? NSLineBreakByWordWrapping : NSLineBreakByTruncatingTail;
    NSAttributedString *text = [[NSAttributedString alloc] initWithString:_note attributes:@{
        NSFontAttributeName: _label.font, NSParagraphStyleAttributeName: style,
    }];
    if (_full) {
        if (lines) *lines = [self lineCountFor:text width:width];
        return text;
    }
    SGRLineCounter *counter = [[SGRLineCounter alloc] initWithWidth:width];
    NSUInteger end = 0;
    NSUInteger count = [counter linesOf:text limit:kPreviewLines end:&end];
    if (lines) *lines = count;
    if (count <= kPreviewLines || end == 0 || end >= _note.length) return text;
    // Keep the space the cut falls on out of the preview's last line.
    while (end > 0 && [[NSCharacterSet whitespaceAndNewlineCharacterSet] characterIsMember:[_note characterAtIndex:end - 1]]) end--;
    return [text attributedSubstringFromRange:NSMakeRange(0, end)];
}

- (NSUInteger)lineCountFor:(NSAttributedString *)text width:(CGFloat)width {
    SGRLineCounter *counter = [[SGRLineCounter alloc] initWithWidth:width];
    return [counter linesOf:text limit:0 end:NULL];
}

- (CGFloat)heightForWidth:(CGFloat)width {
    if (!_note.length || width <= 0) return 0;
    NSUInteger lines = 0;
    NSAttributedString *shown = [self previewAtWidth:width lines:&lines];
    CGFloat height = [shown boundingRectWithSize:CGSizeMake(width, CGFLOAT_MAX)
                                        options:NSStringDrawingUsesLineFragmentOrigin | NSStringDrawingUsesFontLeading
                                        context:nil].size.height;
    return ceil(height) + 2 * kNotePad;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat width = self.bounds.size.width;
    NSUInteger lines = 0;
    NSAttributedString *shown = [self previewAtWidth:width lines:&lines];
    _label.attributedText = shown;
    _label.frame = CGRectInset(self.bounds, 0, kNotePad);
    if (!_full) {
        self.accessibilityHint = lines >= kPreviewLines && shown.length < _note.length ? @"Opens the whole note" : nil;
    }
}

- (void)openNote {
    if (!_note.length) return;
    SGRAlbumNotesSheet *sheet = [[SGRAlbumNotesSheet alloc] initWithAlbum:_album artist:_artist note:_note
                                                                   field:SGRNeutralField()];
    UIViewController *top = SGTopController();
    if (!top) return;
    sheet.modalPresentationStyle = UIModalPresentationPageSheet;
    [top presentViewController:sheet animated:YES completion:nil];
}

@end

@implementation SGRAlbumNotesSheet {
    NSString *_album;
    NSString *_artist;
    NSString *_note;
    UIColor *_field;
    UIScrollView *_scroll;
    UILabel *_title;
    UILabel *_artistLabel;
    UILabel *_body;
    CGFloat _laidWidth;
}

- (instancetype)initWithAlbum:(NSString *)album artist:(NSString *)artist note:(NSString *)note field:(UIColor *)field {
    if (!(self = [super initWithNibName:nil bundle:nil])) return nil;
    _album = [album copy];
    _artist = [artist copy];
    _note = [note copy];
    _field = [field copy] ?: SGRNeutralField();
    return self;
}

- (UILabel *)labelWithText:(NSString *)text font:(UIFont *)font color:(UIColor *)color lines:(NSInteger)lines {
    UILabel *label = [[UILabel alloc] initWithFrame:CGRectZero];
    label.text = text;
    label.font = font;
    label.textColor = color;
    label.numberOfLines = lines;
    return label;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = _field;
    // The sheet is the page's colour, and it takes the dark appearance whatever the system is in,
    // like every pane of the redesign's outside Spotify's navigation stacks.
    self.view.overrideUserInterfaceStyle = UIUserInterfaceStyleDark;

    _scroll = [[UIScrollView alloc] initWithFrame:self.view.bounds];
    _scroll.alwaysBounceVertical = YES;
    [self.view addSubview:_scroll];
    _title = [self labelWithText:_album font:[UIFont boldSystemFontOfSize:22] color:SGRPrimary() lines:0];
    _artistLabel = [self labelWithText:_artist font:[UIFont systemFontOfSize:16] color:SGRSecondary() lines:0];
    _body = [self labelWithText:_note font:[UIFont italicSystemFontOfSize:16] color:SGRPrimary() lines:0];
    for (UIView *view in @[_title, _artistLabel, _body]) [_scroll addSubview:view];
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    CGSize size = _scroll.bounds.size;
    CGFloat width = size.width - 2 * SGRSideMargin;
    if (width <= 0) return;
    // Only when the width changes: laying a label out again on every pass is what a scroll of long
    // notes cannot afford.
    if (fabs(width - _laidWidth) < 0.5) return;
    _laidWidth = width;
    CGFloat y = 28;
    for (UILabel *label in @[_title, _artistLabel, _body]) {
        CGFloat gap = label == _artistLabel ? 4 : (label == _body ? 18 : 0);
        y += gap;
        CGFloat height = [label sizeThatFits:CGSizeMake(width, CGFLOAT_MAX)].height;
        label.frame = CGRectMake(SGRSideMargin, y, width, ceil(height));
        y += ceil(height);
    }
    _scroll.contentSize = CGSizeMake(size.width, y + 40);
}

- (void)viewDidDisappear:(BOOL)animated {
    [super viewDidDisappear:animated];
    // Nothing is kept once it is gone: the note is on the page behind it.
}

@end
