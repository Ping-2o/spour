#import "SGCellShell.h"
#import "SGPageStyle.h"

// Chroma asks for the mask to be off whatever it is passed: the card's corners are drawn by the table,
// and a clip here would cut a switch that is wider than the row.
@implementation SGModUnclippedLayer

- (void)setMasksToBounds:(BOOL)masksToBounds {
    [super setMasksToBounds:NO];
}

@end

@implementation SGModOverflowCell

+ (Class)layerClass {
    return SGModUnclippedLayer.class;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    self.contentView.clipsToBounds = NO;
}

@end

@implementation SGFlagCell

- (instancetype)initWithStyle:(UITableViewCellStyle)style reuseIdentifier:(NSString *)identifier {
    if (!(self = [super initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:identifier])) return nil;
    self.overrideUserInterfaceStyle = UIUserInterfaceStyleDark;
    self.backgroundColor = SGCardBackground();
    self.selectionStyle = UITableViewCellSelectionStyleNone;
    self.contentView.clipsToBounds = NO;
    return self;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    self.contentView.clipsToBounds = NO;
    UIView *accessory = self.accessoryView;
    if (!accessory) return;
    CGRect frame = accessory.frame;
    frame.origin.x = CGRectGetWidth(self.contentView.bounds) - CGRectGetWidth(frame) - 16;
    frame.origin.y = (CGRectGetHeight(self.contentView.bounds) - CGRectGetHeight(frame)) / 2;
    accessory.frame = frame;
}

@end
