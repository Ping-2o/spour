#import "ShaderParts.h"
#import <UIKit/UIKit.h>

static NSString *stringValue(id value) {
    if ([value isKindOfClass:NSString.class]) return value;
    if ([value respondsToSelector:@selector(stringValue)]) return [value stringValue];
    return nil;
}

static double doubleValue(id value, double fallback) {
    return [value respondsToSelector:@selector(doubleValue)] ? [value doubleValue] : fallback;
}

UIColor *SGShaderColorFromString(NSString *hex) {
    if (![hex isKindOfClass:NSString.class]) return nil;
    NSString *digits = [hex hasPrefix:@"#"] ? [hex substringFromIndex:1] : hex;
    if (digits.length != 6 && digits.length != 8) return nil;
    unsigned long long value = 0;
    if (![[NSScanner scannerWithString:digits] scanHexLongLong:&value]) return nil;
    if (digits.length == 6) value = (value << 8) | 0xFF;
    return [UIColor colorWithRed:((value >> 24) & 0xFF) / 255.0
                           green:((value >> 16) & 0xFF) / 255.0
                            blue:((value >> 8) & 0xFF) / 255.0
                           alpha:(value & 0xFF) / 255.0];
}

@implementation SGShaderParam
+ (instancetype)paramWithDictionary:(NSDictionary *)dictionary {
    if (![dictionary isKindOfClass:NSDictionary.class]) return nil;
    SGShaderParam *param = [SGShaderParam new];
    param.identifier = stringValue(dictionary[@"identifier"]) ?: stringValue(dictionary[@"id"]);
    param.label = stringValue(dictionary[@"label"]) ?: param.identifier;
    param.type = (SGShaderParamType)[dictionary[@"type"] integerValue];
    param.minimum = doubleValue(dictionary[@"minimum"], 0);
    param.maximum = doubleValue(dictionary[@"maximum"], 1);
    param.step = doubleValue(dictionary[@"step"], 0);
    param.options = [dictionary[@"options"] isKindOfClass:NSArray.class] ? dictionary[@"options"] : nil;
    param.defaultValue = dictionary[@"defaultValue"] ?: dictionary[@"default"];
    param.slot = (NSUInteger)[dictionary[@"slot"] unsignedIntegerValue];
    param.group = stringValue(dictionary[@"group"]);
    if (!param.defaultValue) {
        switch (param.type) {
            case SGShaderParamTypeToggle: param.defaultValue = @NO; break;
            case SGShaderParamTypeColor: param.defaultValue = @"#FFFFFF"; break;
            case SGShaderParamTypeChoice: param.defaultValue = param.options.firstObject ?: @0; break;
            case SGShaderParamTypeText: param.defaultValue = @""; break;
            default: param.defaultValue = @(param.minimum); break;
        }
    }
    return param.identifier.length ? param : nil;
}

- (id)valueForStored:(id)stored {
    if (!stored) return self.defaultValue;
    switch (self.type) {
        case SGShaderParamTypeNumber: {
            double value = doubleValue(stored, NAN);
            if (isnan(value)) return self.defaultValue;
            return @(MIN(MAX(value, self.minimum), self.maximum));
        }
        case SGShaderParamTypeToggle:
            return @([stored boolValue]);
        case SGShaderParamTypeChoice:
            if ([self.options containsObject:stored]) return stored;
            if ([stored respondsToSelector:@selector(integerValue)]) {
                NSInteger index = [stored integerValue];
                if (index >= 0 && index < (NSInteger)self.options.count) return self.options[index];
            }
            return self.defaultValue;
        case SGShaderParamTypeColor: {
            if ([stored isKindOfClass:UIColor.class]) return stored;
            if ([stored isKindOfClass:NSString.class]) return SGShaderColorFromString(stored) ?: self.defaultValue;
            return self.defaultValue;
        }
        default:
            return stored;
    }
}
@end

@implementation SGShaderText
+ (instancetype)textWithDictionary:(NSDictionary *)dictionary {
    if (![dictionary isKindOfClass:NSDictionary.class]) return nil;
    SGShaderText *text = [SGShaderText new];
    text.identifier = stringValue(dictionary[@"identifier"]) ?: stringValue(dictionary[@"id"]);
    text.pattern = stringValue(dictionary[@"pattern"]);
    text.font = stringValue(dictionary[@"font"]);
    text.size = doubleValue(dictionary[@"size"], 12);
    text.weight = doubleValue(dictionary[@"weight"], UIFontWeightRegular);
    text.maxWidth = doubleValue(dictionary[@"maxWidth"], 0);
    text.slot = (NSUInteger)[dictionary[@"slot"] unsignedIntegerValue];
    return text.identifier.length ? text : nil;
}
@end

@implementation SGShaderImage
+ (instancetype)imageWithDictionary:(NSDictionary *)dictionary {
    if (![dictionary isKindOfClass:NSDictionary.class]) return nil;
    SGShaderImage *image = [SGShaderImage new];
    image.identifier = stringValue(dictionary[@"identifier"]) ?: stringValue(dictionary[@"id"]);
    image.sha256 = stringValue(dictionary[@"sha256"]);
    image.slot = (NSUInteger)[dictionary[@"slot"] unsignedIntegerValue];
    image.width = (NSUInteger)[dictionary[@"width"] unsignedIntegerValue];
    image.height = (NSUInteger)[dictionary[@"height"] unsignedIntegerValue];
    image.bytes = (NSUInteger)[dictionary[@"bytes"] unsignedIntegerValue];
    image.mips = [dictionary[@"mips"] boolValue];
    image.problem = stringValue(dictionary[@"problem"]);
    return image.identifier.length ? image : nil;
}
@end

@implementation SGShaderImageSlot
- (void)dealloc {
    _texture = nil;
    _image = nil;
}
@end

@implementation SGShaderHealth
- (NSString *)error {
    if (self.report[@"error"]) return stringValue(self.report[@"error"]);
    if (!self.failed) return nil;
    return [NSString stringWithFormat:@"the shader failed on %@", self.failed];
}
@end
