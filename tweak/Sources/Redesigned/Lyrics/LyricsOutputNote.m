// The output note (LyricsOutputNote.h): the audio route's name, read from AVAudioSession.
#import "Core/SGCore.h"
#import "Settings/SGPageStyle.h"
#import "LyricsOutputNote.h"
#import <AVFoundation/AVFoundation.h>

@implementation SGRLyricsOutputNote {
    UILabel *_label;
}

+ (CGFloat)height { return 30; }

- (instancetype)initWithFrame:(CGRect)frame {
    if (!(self = [super initWithFrame:frame])) return nil;
    _label = [UILabel new];
    _label.font = SGSubtitleFont();
    _label.textColor = SGGrey();
    _label.textAlignment = NSTextAlignmentCenter;
    _label.adjustsFontSizeToFitWidth = YES;
    _label.minimumScaleFactor = 0.8;
    [self addSubview:_label];
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(showOutput)
                                               name:AVAudioSessionRouteChangeNotification object:nil];
    [self showOutput];
    return self;
}

- (void)dealloc {
    [NSNotificationCenter.defaultCenter removeObserver:self];
}

- (void)showOutput {
    NSString *name = AVAudioSession.sharedInstance.currentRoute.outputs.firstObject.portName;
    _label.text = name.length ? [NSString stringWithFormat:@"Audio output: %@", name] : @"Output unknown";
    [self setNeedsLayout];
}

- (void)layoutSubviews {
    [super layoutSubviews];
    _label.frame = CGRectInset(self.bounds, 16, 0);
}

@end
