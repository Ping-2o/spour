#import "Core/SGCore.h"
#import "Shared/SongRecognition/SGSongFind.h"
#import "Shared/SongRecognition/SGSongWaveTile.h"
#import "SGSongFindCell.h"

@implementation SGSongFindCell {
    SGSongFind *_find;
    NSString *_meta;
    UIView *_tile;
    UIImageView *_cover;
    UIImageView *_placeholder;
    UIImageView *_glyph;
    SGSongWaveTile *_wave;
    UILabel *_title;
    UILabel *_artist;
    UILabel *_detail;
    UIButton *_more;
    UIActivityIndicatorView *_spinner;
}

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (!self) return nil;
    _tile = [UIView new];
    _tile.layer.cornerRadius = 10;
    _tile.backgroundColor = [UIColor colorWithWhite:1 alpha:0.08];
    [self.contentView addSubview:_tile];

    _cover = [UIImageView new];
    _cover.contentMode = UIViewContentModeScaleAspectFill;
    _cover.clipsToBounds = YES;
    _cover.layer.cornerRadius = 10;
    [_tile addSubview:_cover];
    _placeholder = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"music.note"]];
    _placeholder.tintColor = [UIColor colorWithWhite:1 alpha:0.4];
    _placeholder.contentMode = UIViewContentModeCenter;
    [_tile addSubview:_placeholder];
    _glyph = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"waveform"]];
    _glyph.tintColor = [UIColor colorWithWhite:1 alpha:0.5];
    [_tile addSubview:_glyph];

    _title = [UILabel new];
    _title.font = [UIFont preferredFontForTextStyle:UIFontTextStyleBody];
    _title.textColor = UIColor.labelColor;
    [self.contentView addSubview:_title];
    _artist = [UILabel new];
    _artist.font = [UIFont preferredFontForTextStyle:UIFontTextStyleSubheadline];
    _artist.textColor = UIColor.secondaryLabelColor;
    [self.contentView addSubview:_artist];
    _detail = [UILabel new];
    _detail.font = [UIFont preferredFontForTextStyle:UIFontTextStyleCaption1];
    _detail.textColor = UIColor.tertiaryLabelColor;
    [self.contentView addSubview:_detail];
    _wave = [SGSongWaveTile new];
    _wave.backgroundColor = UIColor.clearColor;
    [self.contentView addSubview:_wave];

    _more = [UIButton buttonWithType:UIButtonTypeSystem];
    [_more setImage:[UIImage systemImageNamed:@"ellipsis"] forState:UIControlStateNormal];
    _more.tintColor = UIColor.secondaryLabelColor;
    [self.contentView addSubview:_more];
    _spinner = [[UIActivityIndicatorView alloc] initWithActivityIndicatorStyle:UIActivityIndicatorViewStyleMedium];
    [self.contentView addSubview:_spinner];
    return self;
}

- (UIButton *)more { return _more; }
- (UIActivityIndicatorView *)spinner { return _spinner; }

- (void)show:(SGSongFind *)find note:(NSString *)note {
    _find = find;
    _title.text = find.found ? (find.title.length ? find.title : @"Found") : @"No Match";
    _artist.text = find.artist.length ? find.artist : note;
    _meta = note;
    _detail.text = find.found
        ? [NSString stringWithFormat:@"Listened %ld s · matched at %@", (long)find.listened,
           [self time:find.matchedAt]]
        : [NSString stringWithFormat:@"Listened %ld s", (long)find.listened];
    _cover.image = find.cover;
    _cover.hidden = _cover.image == nil;
    _placeholder.hidden = !_cover.hidden;
    _glyph.hidden = _cover.hidden;
    _wave.levels = find.levels;
    _wave.progress = 0;
    _spinner.hidden = YES;
    [_spinner stopAnimating];
    _more.hidden = NO;
    [self setNeedsLayout];
}

- (void)showPlaying:(BOOL)playing current:(BOOL)current time:(double)time {
    _more.hidden = playing;
    _spinner.hidden = !playing;
    if (playing) [_spinner startAnimating]; else [_spinner stopAnimating];
    if (current && _find.seconds > 0) {
        _wave.progress = MIN(1, time / _find.seconds);
        _detail.text = [NSString stringWithFormat:@"%@ / %@", [self time:time], [self time:_find.seconds]];
    }
}

- (NSString *)time:(double)seconds {
    NSInteger total = (NSInteger)MAX(0, seconds);
    return [NSString stringWithFormat:@"%ld:%02ld", (long)(total / 60), (long)(total % 60)];
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGRect bounds = self.contentView.bounds;
    CGFloat inset = 12, tile = 44;
    _tile.frame = CGRectMake(inset, (CGRectGetHeight(bounds) - tile) / 2, tile, tile);
    _cover.frame = _tile.bounds;
    _placeholder.frame = _tile.bounds;
    _glyph.frame = _tile.bounds;
    CGFloat right = CGRectGetWidth(bounds) - inset;
    _more.frame = CGRectMake(right - 30, (CGRectGetHeight(bounds) - 30) / 2, 30, 30);
    _spinner.center = _more.center;
    CGFloat text = CGRectGetMaxX(_tile.frame) + 12;
    CGFloat width = right - 40 - text;
    _title.frame = CGRectMake(text, 10, width, 20);
    _artist.frame = CGRectMake(text, 30, width, 18);
    _detail.frame = CGRectMake(text, 49, width, 14);
    _wave.frame = CGRectMake(text, 66, width, 16);
}

@end
