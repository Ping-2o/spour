// A row of columns for a recap card (the months of a year, the days of a week): each with a bar,
// a name under it and its value, the tallest or the picked one in the accent.
#import <UIKit/UIKit.h>

@interface SGRecapColumns : UIView

@property (nonatomic, copy) NSArray<NSNumber *> *values;
@property (nonatomic, copy) NSArray<NSString *> *labels;
@property (nonatomic, copy) NSArray<NSString *> *valueTexts;
@property (nonatomic, strong) UIColor *accent;
@property (nonatomic) NSInteger highlight;   // -1 for the tallest
@property (nonatomic) BOOL grown;

- (void)build;
- (void)paint;
- (CGRect)barFrame:(NSInteger)index grown:(BOOL)grown;
- (void)growAfter:(NSTimeInterval)delay;

@end
