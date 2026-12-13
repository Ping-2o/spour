// The table cells of the stats pages, one per part: the hero with the cover and the total, the
// facts row, the hours clock, the streaks, the shelves of top items and their tiles, the period
// controls, the note, and the chart's title, bars and note.
#import <UIKit/UIKit.h>

@class SGStatsBarsView;
@class SGStatsClockView;
@class SGStatsControls;
@class SGStatsItem;
@class SGStatsTile;
@class SGStatsArtwork;

@interface SGStatsCell : UITableViewCell
@end

@interface SGStatsListCell : UITableViewCell
@end

@interface SGStatsNoteCell : SGStatsCell
@property (nonatomic, copy) NSString *note;
+ (UIFont *)font;
+ (CGFloat)heightFor:(NSString *)note width:(CGFloat)width;
@end

@interface SGStatsHeroCell : SGStatsCell
@property (nonatomic, copy) void (^totalTapped)(void);
- (void)showCover:(UIImage *)cover dissolve:(UIImage *)dissolve field:(UIColor *)field animated:(BOOL)animated;
- (void)showCaption:(NSString *)caption total:(NSString *)total line:(NSString *)line;
+ (UIFont *)captionFont;
+ (UIFont *)totalFont;
+ (UIFont *)lineFont;
+ (CGFloat)coverHeightFor:(CGFloat)width;
+ (CGFloat)textHeight;
@end

@interface SGStatsFactsCell : SGStatsCell
- (void)showNumbers:(NSArray<NSString *> *)numbers captions:(NSArray<NSString *> *)captions colors:(NSArray<UIColor *> *)colors;
+ (UIFont *)numberFont;
+ (UIFont *)captionFont;
+ (CGFloat)height;
@end

@interface SGStatsStreaksCell : SGStatsCell
- (void)showCurrent:(NSInteger)current best:(NSInteger)best;
+ (UIFont *)numberFont;
+ (UIFont *)captionFont;
+ (CGFloat)height;
@end

@interface SGStatsClockCell : SGStatsCell
- (void)showHours:(NSArray<NSNumber *> *)hours;
+ (UIFont *)captionFont;
+ (CGFloat)height;
@end

@interface SGStatsControlsCell : SGStatsCell
@property (nonatomic, strong) SGStatsControls *controls;
+ (CGFloat)height;
@end

@interface SGStatsChartTitleCell : SGStatsListCell
@property (nonatomic, readonly) UILabel *title;
@property (nonatomic, readonly) UILabel *caption;
+ (UIFont *)titleFont;
+ (UIFont *)captionFont;
+ (CGFloat)height;
@end

@interface SGStatsChartNoteCell : SGStatsListCell
@property (nonatomic, copy) NSString *note;
+ (UIFont *)font;
+ (CGFloat)heightFor:(NSString *)note width:(CGFloat)width;
@end

@interface SGStatsChartCell : SGStatsCell
@property (nonatomic, readonly) SGStatsBarsView *bars;
@property (nonatomic, readonly) UILabel *left;
@property (nonatomic, readonly) UILabel *right;
+ (UIFont *)headerFont;
+ (CGFloat)height;
@end

@interface SGStatsRankCell : SGStatsListCell
- (void)showItem:(SGStatsItem *)item place:(NSInteger)place compared:(BOOL)compared round:(BOOL)round run:(NSString *)run last:(BOOL)last;
+ (UIFont *)placeFont;
+ (UIFont *)moveFont;
+ (UIFont *)nameFont;
+ (UIFont *)detailFont;
+ (UIFont *)runFont;
+ (CGFloat)heightWithRun:(BOOL)run;
@end

@interface SGStatsRowCell : SGStatsCell
- (void)showItem:(SGStatsItem *)item place:(NSInteger)place last:(BOOL)last;
+ (UIFont *)nameFont;
+ (UIFont *)detailFont;
+ (CGFloat)height;
@end

@interface SGStatsShelfCell : SGStatsCell
@property (nonatomic, copy) void (^opened)(SGStatsItem *item);
@property (nonatomic) BOOL round;
- (void)showItems:(NSArray<SGStatsItem *> *)items;
+ (UIFont *)nameFont;
+ (UIFont *)detailFont;
+ (CGFloat)sideRound:(BOOL)round;
+ (CGFloat)heightRound:(BOOL)round;
@end

@interface SGStatsTile : UIControl
@property (nonatomic, strong) SGStatsItem *item;
@property (nonatomic, readonly) SGStatsArtwork *artwork;
@property (nonatomic, readonly) UILabel *name;
@property (nonatomic, readonly) NSString *detail;
@property (nonatomic) BOOL round;
@end
