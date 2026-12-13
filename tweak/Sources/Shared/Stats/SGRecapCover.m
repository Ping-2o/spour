#import "SGRecapCover.h"
#import "SGStatsArtwork.h"
#import "SGStatsItem.h"

@interface SGRecapCover ()
@property (nonatomic, copy) NSString *address;
@property (nonatomic) CGFloat side;
@end

@implementation SGRecapCover

- (instancetype)initWithItem:(SGStatsItem *)item side:(CGFloat)side {
    if ((self = [super initWithFrame:CGRectMake(0, 0, side, side)])) {
        _address = item.artwork;
        _side = side;
        self.contentMode = UIViewContentModeScaleAspectFill;
        self.clipsToBounds = YES;
        self.backgroundColor = [UIColor colorWithWhite:1 alpha:0.1];
        self.image = [UIImage systemImageNamed:@"music.note"];
        self.tintColor = [UIColor colorWithWhite:1 alpha:0.5];
        [self fill];
    }
    return self;
}

- (void)setRound:(BOOL)round {
    _round = round;
    [self layoutIfNeeded];
}

- (void)layoutSubviews {
    [super layoutSubviews];
    self.layer.cornerRadius = self.round ? MIN(CGRectGetWidth(self.bounds), CGRectGetHeight(self.bounds)) / 2 : 8;
}

- (void)fill {
    __weak SGRecapCover *weak = self;
    SGStatsCover(self.address, ^(UIImage *image) {
        if (image) weak.image = image;
    });
}

- (CGSize)intrinsicContentSize {
    return CGSizeMake(self.side, self.side);
}

@end
