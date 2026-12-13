// The shader parameter control and the page that stacks them (LyricsParamControl.h).
#import "Core/SGCore.h"
#import "Settings/SGPageStyle.h"
#import "Shared/Lyrics/LyricsDocument.h"
#import "LyricsShader.h"
#import "LyricsShaderStore.h"
#import "LyricsParamControl.h"

static const CGFloat kControlHeight = 56;

@implementation SGRLyricsParamControl {
    NSString *_shader;
    SGLyrParam *_param;
    UILabel *_label, *_value;
    UISwitch *_toggle;
    UIColorWell *_well;
    UISlider *_slider;
}

- (instancetype)initWithShader:(NSString *)shader param:(SGLyrParam *)param {
    if (!(self = [super initWithFrame:CGRectMake(0, 0, 320, kControlHeight)])) return nil;
    _shader = [shader copy];
    _param = param;
    _label = [UILabel new];
    _label.text = param.label.length ? param.label : param.identifier;
    _label.font = SGTitleFont();
    _label.textColor = UIColor.whiteColor;
    [self addSubview:_label];

    switch (param.type) {
        case SGLyrParamToggle: {
            _toggle = [UISwitch new];
            [_toggle addTarget:self action:@selector(paramsChanged:) forControlEvents:UIControlEventValueChanged];
            [self addSubview:_toggle];
            break;
        }
        case SGLyrParamColor: {
            _well = [UIColorWell new];
            [_well addTarget:self action:@selector(paramsChanged:) forControlEvents:UIControlEventValueChanged];
            [self addSubview:_well];
            break;
        }
        case SGLyrParamNumber: {
            // The dump's control has a switch and a colour well only; a number gets a slider of its
            // own, the mod's addition, since otherwise it could not be set.
            _value = [UILabel new];
            _value.font = [UIFont monospacedDigitSystemFontOfSize:13 weight:UIFontWeightRegular];
            _value.textColor = SGGrey();
            _value.textAlignment = NSTextAlignmentRight;
            _slider = [UISlider new];
            _slider.minimumValue = (float)param.minimum;
            _slider.maximumValue = (float)MAX(param.maximum, param.minimum + 0.01);
            _slider.minimumTrackTintColor = SGGreen();
            [_slider addTarget:self action:@selector(paramsChanged:) forControlEvents:UIControlEventValueChanged];
            [self addSubview:_value];
            [self addSubview:_slider];
            break;
        }
        case SGLyrParamChoice:
            break;
    }
    [self readValue];
    return self;
}

- (NSString *)shader { return _shader; }
- (SGLyrParam *)param { return _param; }

+ (CGFloat)height { return kControlHeight; }

- (void)readValue {
    id stored = SGRLyricsShaderParam(_shader, _param.identifier, _param.defaultValue);
    switch (_param.type) {
        case SGLyrParamToggle:
            _toggle.on = [stored respondsToSelector:@selector(boolValue)] ? [stored boolValue] : NO;
            break;
        case SGLyrParamColor:
            _well.selectedColor = SGRLyricsShaderColor(_shader, _param.identifier, UIColor.whiteColor);
            break;
        case SGLyrParamNumber: {
            double number = [stored isKindOfClass:NSNumber.class] ? [stored doubleValue] : 0;
            _slider.value = (float)MAX(_slider.minimumValue, MIN(_slider.maximumValue, number));
            _value.text = [NSString stringWithFormat:@"%.2f", _slider.value];
            break;
        }
        case SGLyrParamChoice:
            break;
    }
}

- (void)stored {
    switch (_param.type) {
        case SGLyrParamToggle: SGRSetLyricsShaderParam(_shader, _param.identifier, @(_toggle.isOn)); break;
        case SGLyrParamColor: SGRSetLyricsShaderColor(_shader, _param.identifier, _well.selectedColor); break;
        case SGLyrParamNumber: SGRSetLyricsShaderParam(_shader, _param.identifier, @(_slider.value)); break;
        case SGLyrParamChoice: break;
    }
}

- (void)paramsChanged:(id)sender {
    [self stored];
    if (_slider) _value.text = [NSString stringWithFormat:@"%.2f", _slider.value];
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat width = self.bounds.size.width, height = self.bounds.size.height;
    if (!_slider) {
        _label.frame = CGRectMake(0, 0, width - 70, height);
        UIView *control = _toggle ?: _well;
        control.frame = CGRectMake(width - CGRectGetWidth(control.bounds), (height - CGRectGetHeight(control.bounds)) / 2,
                                   CGRectGetWidth(control.bounds), CGRectGetHeight(control.bounds));
        return;
    }
    _label.frame = CGRectMake(0, 4, width - 60, 22);
    _value.frame = CGRectMake(width - 60, 4, 60, 22);
    _slider.frame = CGRectMake(0, 30, width, 28);
}

@end

@implementation SGRLyricsParamsPage {
    NSString *_shader;
    UIScrollView *_scroll;
    UIStackView *_content;
}

- (instancetype)initWithShader:(NSString *)shader {
    if (!(self = [super initWithNibName:nil bundle:nil])) return nil;
    _shader = [shader copy];
    self.title = @"Shader parameters";
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = SGPageBackground();
    self.overrideUserInterfaceStyle = UIUserInterfaceStyleDark;
    _scroll = [[UIScrollView alloc] initWithFrame:self.view.bounds];
    _scroll.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    [self.view addSubview:_scroll];

    NSArray<SGLyrParam *> *params = [SGRLyricsShaderLibrary.shared shaderFor:_shader].params;
    NSMutableArray<UIView *> *controls = [NSMutableArray array];
    for (SGLyrParam *param in params) [controls addObject:[[SGRLyricsParamControl alloc] initWithShader:_shader param:param]];
    if (!controls.count) {
        UILabel *empty = [UILabel new];
        empty.text = @"This shader has no parameters.";
        empty.font = SGTitleFont();
        empty.textColor = SGGrey();
        empty.textAlignment = NSTextAlignmentCenter;
        [controls addObject:empty];
    }
    _content = [[UIStackView alloc] initWithArrangedSubviews:controls];
    _content.axis = UILayoutConstraintAxisVertical;
    _content.spacing = 8;
    _content.translatesAutoresizingMaskIntoConstraints = NO;
    [_scroll addSubview:_content];
    [NSLayoutConstraint activateConstraints:@[
        [_content.topAnchor constraintEqualToAnchor:_scroll.contentLayoutGuide.topAnchor constant:24],
        [_content.bottomAnchor constraintEqualToAnchor:_scroll.contentLayoutGuide.bottomAnchor constant:-24],
        [_content.leadingAnchor constraintEqualToAnchor:_scroll.frameLayoutGuide.leadingAnchor constant:20],
        [_content.trailingAnchor constraintEqualToAnchor:_scroll.frameLayoutGuide.trailingAnchor constant:-20],
    ]];
    for (UIView *control in controls) {
        if ([control isKindOfClass:SGRLyricsParamControl.class])
            [control.heightAnchor constraintEqualToConstant:[SGRLyricsParamControl height]].active = YES;
    }
}

@end

SGModRow *SGRLyricsParamsRow(void) {
    return SGWithSymbol(SGPageRow(@"Shader parameters", ^UIViewController *{
        return [[SGRLyricsParamsPage alloc] initWithShader:SGRLyricsShaderNow()];
    }), @"dial.medium");
}
