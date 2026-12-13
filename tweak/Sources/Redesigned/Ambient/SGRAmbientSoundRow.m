#import "Redesigned/Ambient/SGRAmbientSoundRow.h"
#import "Redesigned/Kit/SGRKit.h"

@implementation SGRAmbientSoundRow {
    UIView *_lit;
    NSString *_soundID;
    BOOL _on;
    BOOL _locked;
    UIControl *_toggle;
    SGRAmbientSlider *_slider;
    UILabel *_name;
    UIImageView *_symbol;
    UIView *_knob;
}

- (instancetype)initWithName:(NSString *)name symbol:(NSString *)symbol {
    if (!(self = [super initWithFrame:CGRectZero])) return nil;
    self.backgroundColor = UIColor.clearColor;
    _lit = [UIView new];
    _lit.backgroundColor = [SGRPrimary() colorWithAlphaComponent:0.06];
    _lit.layer.cornerRadius = 14;
    [self addSubview:_lit];
    _symbol = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:symbol]];
    _symbol.tintColor = SGRSecondary();
    _symbol.contentMode = UIViewContentModeCenter;
    [self addSubview:_symbol];
    _name = [UILabel new];
    _name.text = name;
    _name.font = SGRFont(UIFontTextStyleSubheadline, UIFontWeightMedium, UIContentSizeCategoryExtraExtraLarge);
    _name.textColor = SGRPrimary();
    [self addSubview:_name];
    _slider = [[SGRAmbientSlider alloc] initWithFrame:CGRectZero];
    __weak typeof(self) weak = self;
    _slider.onChange = ^(float value) {
        typeof(self) self = weak;
        if (!self) return;
        self->_on = value > 0.001;
        [self setNeedsLayout];
        if (self.onSlide) self.onSlide(value);
    };
    [self addSubview:_slider];
    _toggle = [UIControl new];
    _toggle.backgroundColor = [SGRPrimary() colorWithAlphaComponent:0.18];
    _toggle.layer.cornerRadius = 10;
    _knob = [UIView new];
    _knob.backgroundColor = SGRPrimary();
    _knob.layer.cornerRadius = 8;
    [_toggle addSubview:_knob];
    [_toggle addTarget:self action:@selector(toggled) forControlEvents:UIControlEventTouchUpInside];
    [self addSubview:_toggle];
    return self;
}

- (NSString *)soundID { return _soundID; }
- (void)setSoundID:(NSString *)soundID { _soundID = [soundID copy]; }
- (SGRAmbientSlider *)slider { return _slider; }
- (UIView *)toggle { return _toggle; }
- (UILabel *)name { return _name; }
- (NSString *)percent { return [NSString stringWithFormat:@"%d%%", (int)lroundf(_slider.value * 100)]; }
- (BOOL)on { return _on; }

- (void)setOn:(BOOL)on {
    _on = on;
    _slider.alpha = on ? 1 : 0.4f;
    [self setNeedsLayout];
}

- (BOOL)locked { return _locked; }

- (void)setLocked:(BOOL)locked {
    _locked = locked;
    self.userInteractionEnabled = !locked;
    self.alpha = locked ? 0.4f : 1;
}

- (void)toggled {
    if (_locked) return;
    _on = !_on;
    if (_on && _slider.value < 0.05f) _slider.value = 0.5f;
    [self setNeedsLayout];
    if (self.onToggle) self.onToggle(_on);
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat width = self.bounds.size.width, height = self.bounds.size.height;
    _lit.frame = CGRectMake(-8, 2, width + 16, height - 4);
    _symbol.frame = CGRectMake(0, 0, 26, height);
    _name.frame = CGRectMake(30, 0, 96, height);
    _toggle.frame = CGRectMake(width - 38, (height - 20) / 2, 38, 20);
    _knob.frame = CGRectMake(_on ? 20 : 2, 2, 16, 16);
    _toggle.backgroundColor = _on ? SGRAccent() : [SGRPrimary() colorWithAlphaComponent:0.18];
    _slider.frame = CGRectMake(132, 0, MAX(1, width - 132 - 48), height);
}

@end
