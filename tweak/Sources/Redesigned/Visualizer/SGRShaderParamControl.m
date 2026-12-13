#import "SGRShaderParamControl.h"
#import "Shared/Visualizer/Visualizer.h"
#import "Core/SGCore.h"

@implementation SGRShaderParamControl {
    NSString *_shader;
    SGShaderParam *_param;
    UILabel *_label;
    UISwitch *_toggle;
    UIColorWell *_well;
    UIButton *_choice;
    UISlider *_slider;
    UILabel *_number;
}

- (instancetype)initWithShader:(NSString *)shader param:(SGShaderParam *)param {
    if (!(self = [super initWithFrame:CGRectZero])) return nil;
    _shader = [shader copy];
    _param = param;
    self.translatesAutoresizingMaskIntoConstraints = NO;

    _label = [UILabel new];
    _label.text = param.label ?: param.identifier;
    _label.font = [UIFont preferredFontForTextStyle:UIFontTextStyleBody];
    _label.translatesAutoresizingMaskIntoConstraints = NO;
    [self addSubview:_label];

    UIView *control = nil;
    switch (param.type) {
        case SGShaderParamTypeToggle: {
            _toggle = [UISwitch new];
            [_toggle addTarget:self action:@selector(changed) forControlEvents:UIControlEventValueChanged];
            control = _toggle;
            break;
        }
        case SGShaderParamTypeColor: {
            _well = [UIColorWell new];
            [_well addTarget:self action:@selector(changed) forControlEvents:UIControlEventValueChanged];
            control = _well;
            break;
        }
        case SGShaderParamTypeChoice: {
            _choice = [UIButton buttonWithType:UIButtonTypeSystem];
            NSMutableArray<UIAction *> *actions = [NSMutableArray array];
            for (id option in param.options) {
                NSString *name = [option description];
                [actions addObject:[UIAction actionWithTitle:name image:nil identifier:name handler:^(__kindof UIAction *action) {
                    SGSetVisualizerParam(param.identifier, name);
                    [self showChoice];
                }]];
            }
            _choice.menu = [UIMenu menuWithChildren:actions];
            _choice.showsMenuAsPrimaryAction = YES;
            control = _choice;
            break;
        }
        default: {
            _slider = [UISlider new];
            _slider.minimumValue = param.minimum;
            _slider.maximumValue = param.maximum > param.minimum ? param.maximum : param.minimum + 1;
            if (param.step > 0) {
                // A slider has no step of its own: round the value as it is stored.
            }
            [_slider addTarget:self action:@selector(changed) forControlEvents:UIControlEventValueChanged];
            _number = [UILabel new];
            _number.font = [UIFont monospacedDigitSystemFontOfSize:12 weight:UIFontWeightMedium];
            _number.textAlignment = NSTextAlignmentRight;
            _number.translatesAutoresizingMaskIntoConstraints = NO;
            [self addSubview:_number];
            control = _slider;
            break;
        }
    }
    control.translatesAutoresizingMaskIntoConstraints = NO;
    [self addSubview:control];

    [NSLayoutConstraint activateConstraints:@[
        [_label.leadingAnchor constraintEqualToAnchor:self.leadingAnchor],
        [_label.centerYAnchor constraintEqualToAnchor:self.centerYAnchor],
        [control.trailingAnchor constraintEqualToAnchor:self.trailingAnchor],
        [control.centerYAnchor constraintEqualToAnchor:self.centerYAnchor],
        [_label.trailingAnchor constraintLessThanOrEqualToAnchor:control.leadingAnchor constant:-12],
    ]];
    if (_number) {
        [NSLayoutConstraint activateConstraints:@[
            [_number.trailingAnchor constraintEqualToAnchor:control.leadingAnchor constant:-8],
            [_number.centerYAnchor constraintEqualToAnchor:self.centerYAnchor],
            [_number.widthAnchor constraintGreaterThanOrEqualToConstant:40],
        ]];
    }
    [self.heightAnchor constraintGreaterThanOrEqualToConstant:44].active = YES;
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(paramsChanged:)
                                                 name:SGVisualizerParamsDidChangeNotification object:nil];
    [self readValue];
    return self;
}

- (void)dealloc { [[NSNotificationCenter defaultCenter] removeObserver:self]; }

- (NSString *)shader { return _shader; }
- (SGShaderParam *)param { return _param; }

- (void)paramsChanged:(NSNotification *)notification {
    if (self.window) [self readValue];
}

- (void)readValue {
    id value = [_param valueForStored:SGVisualizerParam(_param.identifier, nil)];
    switch (_param.type) {
        case SGShaderParamTypeToggle: _toggle.on = [value boolValue]; break;
        case SGShaderParamTypeColor: {
            UIColor *color = [value isKindOfClass:UIColor.class] ? value :
                ([value isKindOfClass:NSString.class] ? SGShaderColorFromString(value) : nil);
            _well.selectedColor = color ?: UIColor.whiteColor;
            break;
        }
        case SGShaderParamTypeChoice: [_choice setTitle:[value description] forState:UIControlStateNormal]; break;
        default:
            _slider.value = [value doubleValue];
            _number.text =[self format:_slider.value];
            break;
    }
}

- (NSString *)format:(double)value {
    if (_param.step <= 0) return [NSString stringWithFormat:@"%.2f", value];
    NSInteger steps = (NSInteger)llround(value / _param.step);
    return [NSString stringWithFormat:@"%.2f", steps * _param.step];
}

- (void)showChoice {
    id value = SGVisualizerParam(_param.identifier, nil);
    [_choice setTitle:[value description] forState:UIControlStateNormal];
}

- (void)changed {
    [self stored];
    [self readValue];
}

- (void)stored {
    switch (_param.type) {
        case SGShaderParamTypeToggle: SGSetVisualizerParam(_param.identifier, @(_toggle.isOn)); break;
        case SGShaderParamTypeColor: {
            UIColor *color = _well.selectedColor;
            if (!color) return;
            CGFloat red = 1, green = 1, blue = 1, alpha = 1;
            [color getRed:&red green:&green blue:&blue alpha:&alpha];
            SGSetVisualizerParam(_param.identifier, [NSString stringWithFormat:@"#%02X%02X%02X%02X",
                (unsigned)(red * 255), (unsigned)(green * 255), (unsigned)(blue * 255), (unsigned)(alpha * 255)]);
            break;
        }
        case SGShaderParamTypeChoice: {
            if (_choice.titleLabel.text) SGSetVisualizerParam(_param.identifier, _choice.titleLabel.text);
            break;
        }
        default: {
            double value = _slider.value;
            if (_param.step > 0) value = llround(value / _param.step) * _param.step;
            SGSetVisualizerParam(_param.identifier, @(MIN(MAX(value, _param.minimum), _param.maximum)));
            _number.text = [self format:value];
            break;
        }
    }
}
@end
