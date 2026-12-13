// Album redesign: the small parts (AlbumParts.h), kept in one file because each is a few methods over
// its own state and none of them draws a page.
#import "AlbumParts.h"

#pragma mark - SGRAlbumPlace

@implementation SGRAlbumPlace
@end

#pragma mark - SGRAlbumCoverRead

@implementation SGRAlbumCoverRead
@end

#pragma mark - SGRAlbumWidthProbe

@implementation SGRAlbumWidthProbe

- (void)layoutSubviews {
    [super layoutSubviews];
    // The parent's width, not the probe's: the probe is a zero-height marker stretched across the page,
    // and a probe asked for its own width would answer whatever a constraint gave it.
    CGFloat width = self.superview.bounds.size.width;
    if (width > 0 && fabs(width - _appliedWidth) > 0.5) _appliedWidth = width;
}

@end

#pragma mark - SGRLatestBox

@implementation SGRLatestBox
@end

#pragma mark - SGRLineCounter

@implementation SGRLineCounter {
    NSLayoutManager *_layout;
    NSTextContainer *_box;
    NSTextStorage *_storage;
}

- (instancetype)initWithWidth:(CGFloat)width {
    if (!(self = [super init])) return nil;
    _storage = [[NSTextStorage alloc] init];
    _layout = [[NSLayoutManager alloc] init];
    _box = [[NSTextContainer alloc] initWithSize:CGSizeMake(MAX(1, width), CGFLOAT_MAX)];
    // A label has no padding of its own, so neither does the box the lines are counted in.
    _box.lineFragmentPadding = 0;
    [_layout addTextContainer:_box];
    [_storage addLayoutManager:_layout];
    return self;
}

- (NSUInteger)linesOf:(id)text limit:(NSUInteger)limit end:(NSUInteger *)end {
    NSAttributedString *string = [text isKindOfClass:NSAttributedString.class]
        ? (NSAttributedString *)text
        : [[NSAttributedString alloc] initWithString:(NSString *)(text ?: @"")];
    // Replacing the storage's text is what makes the layout lay out again; the same text is a no-op.
    [_storage replaceCharactersInRange:NSMakeRange(0, _storage.length) withAttributedString:string];
    [_layout ensureLayoutForTextContainer:_box];

    __block NSUInteger lines = 0, at = 0;
    NSRange glyphs = [_layout glyphRangeForTextContainer:_box];
    [_layout enumerateLineFragmentsForGlyphRange:glyphs usingBlock:^(CGRect rect, CGRect used, NSTextContainer *container,
                                                                   NSRange glyphRange, BOOL *stop) {
        NSRange characters = [self->_layout characterRangeForGlyphRange:glyphRange actualGlyphRange:NULL];
        lines++;
        at = NSMaxRange(characters);
        if (limit && lines >= limit) *stop = YES;
    }];
    if (end) *end = at;
    return lines;
}

@end

#pragma mark - SGRMoreTint

@implementation SGRMoreTint {
    CATextLayer *_glyphLayer;
}

- (instancetype)init {
    if (!(self = [super init])) return nil;
    _glyphLayer = [CATextLayer layer];
    _glyphLayer.alignmentMode = kCAAlignmentCenter;
    _glyphLayer.contentsScale = UIScreen.mainScreen.scale;
    [self addSublayer:_glyphLayer];
    return self;
}

- (void)setGlyph:(NSString *)glyph {
    _glyph = [glyph copy];
    _glyphLayer.string = _glyph;
    _glyphLayer.fontSize = MAX(10, self.bounds.size.height * 0.7);
    [self setNeedsLayout];
}

- (void)setSource:(UIColor *)source {
    _source = source;
    _glyphLayer.foregroundColor = source.CGColor;
}

- (void)setHider:(UIView *)hider {
    _hider = hider;
    [self setNeedsLayout];
}

- (void)layoutSublayers {
    [super layoutSublayers];
    _glyphLayer.frame = self.bounds;
    // The glyph goes while the control it belongs to is off or gone; read on every pass, since a
    // layer cannot observe a view.
    BOOL shown = _hider && !_hider.hidden && _hider.alpha > 0.01;
    _glyphLayer.hidden = !shown;
}

@end

#pragma mark - SGRAlbumTakenOut

@implementation SGRAlbumTakenOut
@end
