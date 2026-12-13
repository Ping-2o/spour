// Lyric: a line with one word missing, four words to fill it with. The line is timed, and with music
// on every other question is a listening one instead: a clip plays and the sung line is picked from
// four. Lyrics come from the same sources the Lyrics page uses (Shared/Games/SGGameLyrics.m).
#import "Redesigned/Games/SGGamePane.h"
#import "Redesigned/Kit/SGRKit.h"
#import "Shared/Games/SGGameMusic.h"
#import <stdlib.h>

#pragma mark - the words

@interface SGLyricWord : NSObject
@property (nonatomic, copy) NSString *text;
@property (nonatomic, copy) NSString *key;
@property (nonatomic) NSRange range;
@property (nonatomic) NSInteger letters;
@property (nonatomic) NSInteger line;
@property (nonatomic) NSInteger position;
@property (nonatomic) BOOL plain;
@property (nonatomic) BOOL alone;
@property (nonatomic) BOOL last;
@end

@implementation SGLyricWord
@end

@interface SGLyricCandidate : NSObject
@property (nonatomic, strong) SGLyricWord *word;
@property (nonatomic) double score;
@end

@implementation SGLyricCandidate
@end

@interface SGLyricQuestion : NSObject
@property (nonatomic, copy) NSString *before;
@property (nonatomic, copy) NSString *after;
@property (nonatomic, copy) NSString *head;
@property (nonatomic, copy) NSString *answer;
@property (nonatomic, copy) NSString *tail;
@property (nonatomic, copy) NSArray<NSString *> *decoys;
@end

@implementation SGLyricQuestion
@end

@interface SGLyricSong : NSObject
@property (nonatomic, copy) NSArray<SGGameLyricLine *> *lines;
@property (nonatomic, copy) NSArray<SGLyricWord *> *words;
@property (nonatomic, strong) NSCountedSet *counts;
@property (nonatomic, strong) NSCountedSet *skeletons;
@property (nonatomic, strong) NSMutableDictionary *midForms;
@property (nonatomic, strong) NSMutableDictionary *firstForms;
@property (nonatomic, strong) NSMutableSet *repeated;
@property (nonatomic, strong) NSMutableSet *lineEnds;
@property (nonatomic, strong) NSSet *common;
+ (instancetype)songWithLines:(NSArray<SGGameLyricLine *> *)lines;
@end

static NSSet *SGCommonWords(void) {
    static NSSet *common;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        common = [NSSet setWithArray:@[@"the", @"a", @"an", @"and", @"to", @"of", @"i", @"you", @"in", @"it",
            @"that", @"is", @"my", @"me", @"we", @"on", @"for", @"with", @"be", @"all", @"so", @"just", @"like",
            @"know", @"don't", @"can't", @"oh", @"yeah", @"no", @"your", @"when", @"what", @"this", @"up", @"out",
            @"got", @"go", @"if", @"at", @"as", @"not", @"have", @"but", @"was", @"were", @"are", @"from", @"they",
            @"she", @"he", @"her", @"him", @"one", @"now", @"never", @"cause", @"'cause", @"gonna", @"wanna",
            @"let", @"get", @"do", @"did", @"does", @"am", @"been", @"will", @"would", @"could", @"should", @"there",
            @"their", @"them", @"then", @"than", @"too", @"very", @"only", @"also", @"into", @"over", @"under"]];
    });
    return common;
}

@implementation SGLyricSong

+ (instancetype)songWithLines:(NSArray<SGGameLyricLine *> *)lines {
    SGLyricSong *song = [SGLyricSong new];
    song.lines = lines;
    song.counts = [NSCountedSet set];
    song.skeletons = [NSCountedSet set];
    song.midForms = [NSMutableDictionary dictionary];
    song.firstForms = [NSMutableDictionary dictionary];
    song.repeated = [NSMutableSet set];
    song.lineEnds = [NSMutableSet set];
    song.common = SGCommonWords();
    NSMutableArray<SGLyricWord *> *words = [NSMutableArray array];
    NSCharacterSet *letters = NSCharacterSet.letterCharacterSet;
    for (NSInteger line = 0; line < (NSInteger)lines.count; line++) {
        NSString *text = lines[line].text;
        NSInteger position = 0;
        NSRange search = NSMakeRange(0, text.length);
        while (search.location < text.length) {
            NSRange space = [text rangeOfCharacterFromSet:NSCharacterSet.whitespaceCharacterSet options:0 range:search];
            NSRange wordRange = NSMakeRange(search.location, (space.location == NSNotFound ? text.length : space.location) - search.location);
            NSString *raw = [text substringWithRange:wordRange];
            NSString *key = [[raw stringByTrimmingCharactersInSet:NSCharacterSet.punctuationCharacterSet] lowercaseString];
            NSInteger count = 0;
            for (NSInteger i = 0; i < (NSInteger)key.length; i++) if ([letters characterIsMember:[key characterAtIndex:i]]) count++;
            if (count) {
                SGLyricWord *word = [SGLyricWord new];
                word.text = raw;
                word.key = key;
                word.range = wordRange;
                word.letters = count;
                word.line = line;
                word.position = position++;
                word.plain = [SGCommonWords() containsObject:key];
                [words addObject:word];
                [song.counts addObject:key];
                NSMutableString *skeleton = [NSMutableString string];
                for (NSInteger i = 0; i < (NSInteger)key.length; i++) [skeleton appendString:@"_"];
                [song.skeletons addObject:skeleton];
            }
            if (space.location == NSNotFound) break;
            search = NSMakeRange(NSMaxRange(space), text.length - NSMaxRange(space));
        }
        if (words.count) ((SGLyricWord *)words.lastObject).last = YES;
    }
    for (SGLyricWord *word in words) {
        if ([song.counts countForObject:word.key] > 1) [song.repeated addObject:word.key];
        if (word.position == 0) song.firstForms[word.key] = @(word.line);
        song.midForms[word.key] = @(word.line);
    }
    song.words = words;
    return song;
}

@end

#pragma mark - the line

@interface SGLyricLinesView : UIView
- (instancetype)initWithQuestion:(SGLyricQuestion *)question;
@property (nonatomic, strong) SGLyricQuestion *question;
@property (nonatomic, strong) UIFont *font;
@property (nonatomic, readonly) UIView *plate;
- (CGFloat)fitWidth:(CGFloat)width height:(CGFloat)height;
- (void)fillWith:(NSString *)word;
@end

@implementation SGLyricLinesView {
    UILabel *_label;
    UIView *_plate;
    NSString *_filled;
    UIColor *_filledColor;
}

- (instancetype)initWithQuestion:(SGLyricQuestion *)question {
    if (!(self = [super initWithFrame:CGRectZero])) return nil;
    _question = question;
    _font = [UIFont systemFontOfSize:24 weight:UIFontWeightSemibold];
    _plate = [UIView new];
    _plate.backgroundColor = [UIColor colorWithWhite:1 alpha:0.06];
    _plate.layer.cornerRadius = 18;
    _plate.layer.cornerCurve = kCACornerCurveContinuous;
    [self addSubview:_plate];
    _label = [UILabel new];
    _label.numberOfLines = 0;
    _label.textAlignment = NSTextAlignmentCenter;
    [self addSubview:_label];
    [self paint];
    return self;
}

- (UIView *)plate { return _plate; }

- (NSString *)accessibilityLabel {
    return _label.text;
}

- (void)setFont:(UIFont *)font {
    _font = font;
    [self paint];
}

- (void)paint {
    NSString *before = _question.before ?: @"";
    NSString *after = _question.after ?: @"";
    NSString *answer = _filled ?: @"       ";
    NSMutableAttributedString *text = [[NSMutableAttributedString alloc] initWithString:
        [NSString stringWithFormat:@"%@ %@ %@", before, answer, after]];
    NSRange range = [text.string rangeOfString:answer options:0 range:NSMakeRange(before.length, MIN(answer.length + 2, text.length - before.length))];
    [text addAttribute:NSFontAttributeName value:_font range:NSMakeRange(0, text.length)];
    [text addAttribute:NSForegroundColorAttributeName value:SGRPrimary() range:NSMakeRange(0, text.length)];
    if (range.location != NSNotFound) {
        [text addAttribute:NSUnderlineStyleAttributeName value:@(NSUnderlineStyleSingle) range:range];
        [text addAttribute:NSUnderlineColorAttributeName value:_filledColor ?: SGRAccent() range:range];
        [text addAttribute:NSForegroundColorAttributeName value:_filledColor ?: SGRPrimary() range:range];
    }
    NSMutableParagraphStyle *style = [NSMutableParagraphStyle new];
    style.alignment = NSTextAlignmentCenter;
    style.lineSpacing = 6;
    [text addAttribute:NSParagraphStyleAttributeName value:style range:NSMakeRange(0, text.length)];
    _label.attributedText = text;
}

- (CGFloat)fitWidth:(CGFloat)width height:(CGFloat)height {
    CGFloat size = 24;
    while (size > 14) {
        _font = [UIFont systemFontOfSize:size weight:UIFontWeightSemibold];
        CGSize fit = [_label sizeThatFits:CGSizeMake(width - 40, CGFLOAT_MAX)];
        if (fit.height <= height - 40) break;
        size -= 2;
    }
    [self paint];
    return size;
}

- (void)fillWith:(NSString *)word {
    _filled = word;
    _filledColor = nil;
    [self paint];
}

- (void)layoutSubviews {
    [super layoutSubviews];
    _plate.frame = self.bounds;
    _label.frame = CGRectInset(self.bounds, 20, 20);
}

- (void)traitCollectionDidChange:(UITraitCollection *)previous {
    [super traitCollectionDidChange:previous];
    [self paint];
}

@end

#pragma mark - listening

@class SGLyricListenRound;

@protocol SGLyricListenHost <NSObject>
- (void)listenAnswered:(BOOL)right elapsed:(NSTimeInterval)elapsed;
- (void)listenDone;
- (void)listenFailed:(NSInteger)why;
@end

@interface SGLyricListenQuestion : NSObject
@property (nonatomic, copy) NSString *answer;
@property (nonatomic, copy) NSArray<NSString *> *decoys;
@property (nonatomic) NSInteger from;
@property (nonatomic) NSInteger until;
@property (nonatomic) NSInteger lineStart;
@property (nonatomic) NSInteger lineEnd;
@end

@implementation SGLyricListenQuestion
@end

@interface SGLyricListenRow : SGGamePress
@property (nonatomic, copy) NSString *label;
@property (nonatomic, readonly) SGGameAnswerState answerState;
- (void)setAnswerState:(SGGameAnswerState)state animated:(BOOL)animated;
@end

@implementation SGLyricListenRow {
    UILabel *_label;
    SGGameAnswerState _answerState;
}

- (instancetype)initWithFrame:(CGRect)frame {
    if (!(self = [super initWithFrame:frame])) return nil;
    self.backgroundColor = [UIColor colorWithWhite:1 alpha:0.08];
    self.layer.cornerRadius = 12;
    _label = [UILabel new];
    _label.font = [UIFont systemFontOfSize:16 weight:UIFontWeightMedium];
    _label.textColor = SGRPrimary();
    _label.numberOfLines = 2;
    [self addSubview:_label];
    return self;
}

- (void)setLabel:(NSString *)label {
    _label.text = label;
    self.accessibilityLabel = label;
}

- (NSString *)label { return _label.text; }
- (SGGameAnswerState)answerState { return _answerState; }

- (void)setAnswerState:(SGGameAnswerState)state animated:(BOOL)animated {
    _answerState = state;
    UIColor *fill = [UIColor colorWithWhite:1 alpha:0.08];
    if (state == SGGameAnswerStateRight) fill = [SGRAccent() colorWithAlphaComponent:0.3];
    else if (state == SGGameAnswerStateWrong) fill = [UIColor.systemRedColor colorWithAlphaComponent:0.28];
    else if (state == SGGameAnswerStateDimmed) fill = [UIColor colorWithWhite:1 alpha:0.03];
    if (animated) [UIView animateWithDuration:0.2 animations:^{ self.backgroundColor = fill; }];
    else self.backgroundColor = fill;
    self.alpha = state == SGGameAnswerStateDimmed ? 0.5 : 1;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    _label.frame = CGRectInset(self.bounds, 14, 8);
}

@end

@interface SGLyricListenRound : UIView
@property (nonatomic, weak) id<SGLyricListenHost> host;
@property (nonatomic, strong) SGGameMusic *music;
- (instancetype)initWithHost:(id<SGLyricListenHost>)host;
- (void)ask:(SGLyricListenQuestion *)question song:(SGGameSong *)song;
- (void)wire:(NSUInteger)session;
- (void)showWaiting:(NSUInteger)session;
- (void)setStatus:(NSString *)status;
- (void)reveal:(NSUInteger)index;
- (void)leave;
@end

@implementation SGLyricListenRound {
    SGGameArtView *_art;
    SGGameProgressLine *_line;
    UILabel *_status;
    NSMutableArray<SGLyricListenRow *> *_rows;
    SGLyricListenQuestion *_question;
    SGGameSong *_song;
    NSUInteger _number;
    NSInteger _right;
    BOOL _listening, _choosing, _revealing;
}

- (instancetype)initWithHost:(id<SGLyricListenHost>)host {
    if (!(self = [super initWithFrame:CGRectZero])) return nil;
    _host = host;
    _art = [[SGGameArtView alloc] initWithName:@"waveform"];
    [self addSubview:_art];
    _line = [[SGGameProgressLine alloc] initWithFrame:CGRectZero];
    [self addSubview:_line];
    _status = [UILabel new];
    _status.font = [UIFont systemFontOfSize:14 weight:UIFontWeightMedium];
    _status.textColor = SGRSecondary();
    _status.textAlignment = NSTextAlignmentCenter;
    _status.numberOfLines = 2;
    [self addSubview:_status];
    _rows = [NSMutableArray array];
    return self;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat width = self.bounds.size.width;
    _art.frame = CGRectMake((width - 56) / 2, 0, 56, 56);
    _line.frame = CGRectMake(0, 68, width, 4);
    _status.frame = CGRectMake(0, 82, width, 40);
    CGFloat y = 132, rowHeight = 52, gap = 8;
    for (SGLyricListenRow *row in _rows) {
        row.frame = CGRectMake(0, y, width, rowHeight);
        y += rowHeight + gap;
    }
}

- (void)ask:(SGLyricListenQuestion *)question song:(SGGameSong *)song {
    _question = question;
    _song = song;
    _right = -1;
    _listening = _choosing = _revealing = NO;
    for (SGLyricListenRow *row in _rows) [row removeFromSuperview];
    [_rows removeAllObjects];
    NSMutableArray<NSString *> *choices = [question.decoys mutableCopy] ?: [NSMutableArray array];
    NSInteger right = arc4random_uniform((uint32_t)MAX(1, choices.count + 1));
    [choices insertObject:question.answer atIndex:MIN(right, (NSInteger)choices.count)];
    _right = [choices indexOfObject:question.answer];
    for (NSInteger i = 0; i < (NSInteger)choices.count; i++) {
        SGLyricListenRow *row = [[SGLyricListenRow alloc] initWithFrame:CGRectZero];
        row.label = choices[i];
        row.tag = i;
        [row addTarget:self action:@selector(rowTapped:) forControlEvents:UIControlEventTouchUpInside];
        [self addSubview:row];
        [_rows addObject:row];
    }
    _status.text = @"Listen, then pick the line you heard.";
    _choosing = YES;
    [self setNeedsLayout];
}

- (void)wire:(NSUInteger)session {
    _number = session;
}

- (void)showWaiting:(NSUInteger)session {
    if (session != _number) return;
    _status.text = @"Listening…";
    _listening = YES;
    [_line setProgress:0 animated:NO];
    [self.music playClip:self.clip from:_question.from until:_question.until voice:YES];
}

- (SGGameClip *)clip {
    SGGameClip *clip = [SGGameClip new];
    clip.uri = _song.uri;
    clip.previewURL = _song.previewURL;
    clip.start = MAX(0, _question.from);
    clip.duration = MAX(1, (_question.until - _question.from) / 1000.0);
    return clip;
}

- (void)setStatus:(NSString *)status {
    _status.text = status;
}

- (void)rowTapped:(SGLyricListenRow *)row {
    if (!_choosing) return;
    _choosing = NO;
    BOOL right = row.tag == _right;
    for (SGLyricListenRow *other in _rows) {
        if (other.tag == _right) [other setAnswerState:SGGameAnswerStateRight animated:YES];
        else if (other == row) [other setAnswerState:SGGameAnswerStateWrong animated:YES];
        else [other setAnswerState:SGGameAnswerStateDimmed animated:YES];
    }
    [self.music stopClip];
    if ([self.host respondsToSelector:@selector(listenAnswered:elapsed:)]) [self.host listenAnswered:right elapsed:0];
}

- (void)reveal:(NSUInteger)index {
    if (_revealing) return;
    _revealing = YES;
    _choosing = NO;
    for (SGLyricListenRow *row in _rows) {
        if (row.tag == _right) [row setAnswerState:SGGameAnswerStateRight animated:YES];
        else [row setAnswerState:SGGameAnswerStateDimmed animated:YES];
    }
}

- (void)leave {
    [self.music stopClip];
    _choosing = _listening = NO;
}

@end

#pragma mark - the music row

@interface SGLyricMusicChoice : SGGamePlate
- (instancetype)initWithOn:(BOOL)on;
@property (nonatomic, readonly) UISwitch *toggle;
@end

@implementation SGLyricMusicChoice {
    SGGameRow *_row;
    UISwitch *_toggle;
}

- (instancetype)initWithOn:(BOOL)on {
    if (!(self = [super initWithFrame:CGRectZero])) return nil;
    self.radius = 14;
    _row = [[SGGameRow alloc] initWithArt:@"music.note"];
    _row.titleLabel.text = @"Music";
    _row.detailLabel.text = on ? @"On" : @"Off";
    [self addSubview:_row];
    _toggle = [[UISwitch alloc] initWithFrame:CGRectZero];
    _toggle.onTintColor = SGRAccent();
    _toggle.on = on;
    [self addSubview:_toggle];
    return self;
}

- (UISwitch *)toggle { return _toggle; }

- (CGSize)sizeThatFits:(CGSize)size {
    return CGSizeMake(size.width, 56);
}

- (void)layoutSubviews {
    [super layoutSubviews];
    _row.frame = CGRectMake(12, 0, self.bounds.size.width - 24, self.bounds.size.height);
    CGSize switchSize = [_toggle sizeThatFits:CGSizeZero];
    _toggle.frame = CGRectMake(self.bounds.size.width - switchSize.width - 16, (self.bounds.size.height - switchSize.height) / 2,
                               switchSize.width, switchSize.height);
}

@end

#pragma mark - the game

@interface SGLyricGame : SGGamePane <SGLyricListenHost>
@end

@implementation SGLyricGame {
    SGGameCoverView *_cover;
    UILabel *_title, *_artists, *_note;
    SGLyricLinesView *_lines;
    SGGameTimerLine *_timer;
    SGGameAnswerList *_answers;
    SGLyricListenRound *_listen;
    SGGameMusic *_music;
    SGLyricMusicChoice *_musicChoice;
    SGLyricSong *_song;
    SGGameSong *_current;
    SGLyricQuestion *_question;
    NSInteger _right, _misses, _asked, _finished;
    NSUInteger _session;
    BOOL _listening, _answered, _withMusic;
}

+ (SGGameKind)game { return SGGameKindLyric; }

- (NSString *)scoreVariant { return @"points"; }
- (NSString *)scoreArt { return @"text.quote"; }

- (NSArray<SGGameStat *> *)resultStats {
    return @[[SGGameStat statWithArt:@"checkmark.circle.fill" title:@"Right" value:[NSString stringWithFormat:@"%ld", (long)_asked]],
             [SGGameStat statWithArt:@"xmark.circle.fill" title:@"Missed" value:[NSString stringWithFormat:@"%ld", (long)_misses]]];
}

- (UIView *)startAccessory {
    _withMusic = SGGameLyricMusic();
    _musicChoice = [[SGLyricMusicChoice alloc] initWithOn:_withMusic];
    [_musicChoice.toggle addTarget:self action:@selector(startChoiceChanged) forControlEvents:UIControlEventValueChanged];
    return _musicChoice;
}

- (void)startChoiceChanged {
    _withMusic = _musicChoice.toggle.on;
    SGGameSetLyricMusic(_withMusic);
    _musicChoice.toggle.on = _withMusic;
}

- (UIView *)makeBoard {
    UIView *board = [UIView new];
    _cover = [[SGGameCoverView alloc] initWithFrame:CGRectZero];
    _cover.radius = 8;
    [board addSubview:_cover];
    _title = [UILabel new];
    _title.font = [UIFont systemFontOfSize:18 weight:UIFontWeightSemibold];
    _title.textColor = SGRPrimary();
    [board addSubview:_title];
    _artists = [UILabel new];
    _artists.font = [UIFont systemFontOfSize:14 weight:UIFontWeightRegular];
    _artists.textColor = SGRSecondary();
    [board addSubview:_artists];
    _note = [self labelWithSize:12 color:SGRTertiary() lines:2];
    [board addSubview:_note];
    _lines = [[SGLyricLinesView alloc] initWithQuestion:[SGLyricQuestion new]];
    [board addSubview:_lines];
    _timer = [[SGGameTimerLine alloc] initWithFrame:CGRectZero];
    [board addSubview:_timer];
    _answers = [[SGGameAnswerList alloc] initWithFrame:CGRectZero];
    _answers.rowHeight = 48;
    __weak typeof(self) weak = self;
    _answers.picked = ^(NSInteger index) { [weak picked:index]; };
    [board addSubview:_answers];
    _listen = [[SGLyricListenRound alloc] initWithHost:self];
    _listen.hidden = YES;
    [board addSubview:_listen];
    return board;
}

- (void)layoutBoard:(UIView *)board inStage:(CGRect)stage {
    board.frame = stage;
    _cover.frame = CGRectMake(0, 0, 52, 52);
    _title.frame = CGRectMake(64, 2, stage.size.width - 64, 24);
    _artists.frame = CGRectMake(64, 26, stage.size.width - 64, 20);
    _note.frame = CGRectMake(0, 58, stage.size.width, 28);
    CGFloat answersHeight = [_answers heightForCount:4];
    _timer.frame = CGRectMake(0, stage.size.height - answersHeight - 18, stage.size.width, 4);
    _answers.frame = CGRectMake(0, stage.size.height - answersHeight, stage.size.width, answersHeight);
    CGFloat linesTop = 92;
    CGFloat linesHeight = MAX(80, CGRectGetMinY(_timer.frame) - linesTop - 12);
    _lines.frame = CGRectMake(0, linesTop, stage.size.width, linesHeight);
    _listen.frame = CGRectMake(0, linesTop, stage.size.width, linesHeight);
}

- (void)startPlay {
    if (self.round <= 1) _asked = _misses = _finished = 0;
    _answered = NO;
    _listening = NO;
    _session++;
    _listen.hidden = YES;
    _answers.hidden = NO;
    _lines.hidden = NO;
    [_timer reset];
    _current = [self nextSong];
    if (!_current) {
        [self finish];
        return;
    }
    _title.text = _current.title;
    _artists.text = _current.artistLine;
    _note.text = nil;
    [_cover setImage:nil animated:NO];
    SGGameLoadImage(_current.coverURL, ^(UIImage *image) { [self->_cover setImage:image animated:YES]; });
    __weak typeof(self) weak = self;
    NSUInteger session = _session;
    SGGameFetchLyricLines(_current, ^(NSArray<SGGameLyricLine *> *lines) {
        SGLyricGame *strong = weak;
        if (!strong || session != strong->_session) return;
        if (!lines.count) {
            strong->_note.text = @"No lyrics for this one -- another song.";
            [strong after:0.8 run:^{ [strong nextRound]; }];
            return;
        }
        strong->_song = [SGLyricSong songWithLines:lines];
        [strong askNext:session];
    });
}

- (SGGameSong *)nextSong {
    if (!self.deck.songs.count) return nil;
    return self.deck.songs[(self.round - 1) % self.deck.songs.count];
}

- (void)askNext:(NSUInteger)session {
    if (session != _session || !_song.lines.count) return;
    if (_withMusic && (self.round % 2 == 0) && _current.previewURL) {
        [self askListen];
        return;
    }
    [self askText];
}

- (void)askText {
    SGGameLyricLine *line = _song.lines[arc4random_uniform((uint32_t)_song.lines.count)];
    NSArray *words = [line.text componentsSeparatedByCharactersInSet:NSCharacterSet.whitespaceCharacterSet];
    NSMutableArray<NSString *> *clean = [NSMutableArray array];
    for (NSString *word in words) if (word.length) [clean addObject:word];
    if (clean.count < 3) {
        [self nextRound];
        return;
    }
    NSInteger target = 0;
    for (NSInteger i = 0; i < (NSInteger)clean.count; i++) {
        NSString *key = [clean[i] lowercaseString];
        if (![SGCommonWords() containsObject:key] && clean[i].length > clean[target].length) target = i;
    }
    NSString *answer = clean[target];
    NSMutableArray *before = [[clean subarrayWithRange:NSMakeRange(0, target)] mutableCopy];
    NSMutableArray *after = [[clean subarrayWithRange:NSMakeRange(target + 1, clean.count - target - 1)] mutableCopy];
    SGLyricQuestion *question = [SGLyricQuestion new];
    question.before = [before componentsJoinedByString:@" "];
    question.after = [after componentsJoinedByString:@" "];
    question.answer = answer;
    question.head = before.count ? before.lastObject : nil;
    question.tail = after.count ? after.firstObject : nil;
    question.decoys = [self decoysFor:answer count:3];
    _question = question;
    _right = 0;
    NSMutableArray *choices = [question.decoys mutableCopy];
    [choices insertObject:answer atIndex:0];
    for (NSInteger i = choices.count - 1; i > 0; i--) {
        NSInteger j = arc4random_uniform((uint32_t)(i + 1));
        [choices exchangeObjectAtIndex:i withObjectAtIndex:j];
    }
    _right = [choices indexOfObject:answer];
    _lines.question = question;
    [_lines fillWith:nil];
    [_answers resetStates];
    [_answers showWords:choices animated:YES];
    _answers.enabled = YES;
    _answers.hidden = NO;
    _lines.hidden = NO;
    _listen.hidden = YES;
    [_timer runFor:20 done:^{ [self timedOut]; }];
    [self playLineMusic];
}

- (NSArray<NSString *> *)decoysFor:(NSString *)answer count:(NSInteger)count {
    NSMutableArray *decoys = [NSMutableArray array];
    for (SGLyricWord *word in _song.words) {
        if (decoys.count >= count) break;
        if (word.letters < 3) continue;
        if ([word.key isEqualToString:answer.lowercaseString]) continue;
        if ([decoys containsObject:word.text]) continue;
        if (labs((long)word.letters - (long)answer.length) > 5) continue;
        [decoys addObject:word.text];
    }
    NSArray *fallback = @[@"love", @"night", @"heart", @"time", @"away", @"fire"];
    for (NSString *word in fallback) {
        if (decoys.count >= count) break;
        if (![decoys containsObject:word] && ![word isEqualToString:answer]) [decoys addObject:word];
    }
    return decoys;
}

- (void)playLineMusic {
    if (!_withMusic || !_current.previewURL) return;
    SGGameLyricLine *line = [self lineForText:_question.answer];
    if (!line) return;
    SGGameClip *clip = [SGGameClip new];
    clip.uri = _current.uri;
    clip.previewURL = _current.previewURL;
    clip.start = MAX(0, line.start);
    clip.duration = MAX(1, (line.end - line.start) / 1000.0);
    [self music];
    [_music playClip:clip from:line.start until:line.end voice:YES];
    if (_music.dry) _note.text = @"No preview for this song -- words only.";
}

- (SGGameLyricLine *)lineForText:(NSString *)text {
    for (SGGameLyricLine *line in _song.lines) if ([line.text containsString:text]) return line;
    return nil;
}

- (SGGameMusic *)music {
    if (!_music) _music = [[SGGameMusic alloc] initWithContext:self.deck.contextURI];
    return _music;
}

- (void)picked:(NSInteger)index {
    if (_answered) return;
    _answered = YES;
    [_timer stop];
    [_music stopClip];
    _answers.enabled = NO;
    if (index == _right) {
        _asked++;
        [_answers setState:SGGameAnswerStateRight at:index];
        [_lines fillWith:_question.answer];
        NSInteger points = MAX(20, 100 - (NSInteger)_timer.elapsed * 5);
        [self award:points];
        [self after:0.9 run:^{ [self nextRound]; }];
    } else {
        _misses++;
        [_answers setState:SGGameAnswerStateWrong at:index];
        [_answers setState:SGGameAnswerStateRight at:_right];
        [_lines fillWith:_question.answer];
        [self after:1.2 run:^{ [self nextRound]; }];
    }
}

- (void)timedOut {
    if (_answered) return;
    _misses++;
    _answered = YES;
    [_music stopClip];
    _answers.enabled = NO;
    [_answers setState:SGGameAnswerStateRight at:_right];
    [_lines fillWith:_question.answer];
    [self after:1.2 run:^{ [self nextRound]; }];
}

#pragma mark listening rounds

- (void)askListen {
    SGGameLyricLine *line = _song.lines[arc4random_uniform((uint32_t)_song.lines.count)];
    SGLyricListenQuestion *question = [SGLyricListenQuestion new];
    question.answer = line.text;
    NSMutableArray *decoys = [NSMutableArray array];
    for (SGGameLyricLine *other in _song.lines) {
        if (decoys.count >= 3) break;
        if (other == line || other.text.length < 3) continue;
        [decoys addObject:other.text];
    }
    question.decoys = decoys;
    question.from = line.start;
    question.until = line.end;
    question.lineStart = line.start;
    question.lineEnd = line.end;
    _answered = NO;
    _listening = YES;
    _lines.hidden = YES;
    _answers.hidden = YES;
    _listen.hidden = NO;
    _listen.music = [self music];
    [_listen wire:_session];
    [_listen ask:question song:_current];
    [_listen showWaiting:_session];
    [self after:25 run:^{
        if (self->_answered || self->_listen.hidden) return;
        self->_answered = YES;
        self->_misses++;
        [self->_listen reveal:0];
        [self after:1.2 run:^{ [self nextRound]; }];
    }];
}

- (void)listenAnswered:(BOOL)right elapsed:(NSTimeInterval)elapsed {
    if (_answered) return;
    _answered = YES;
    if (right) {
        _asked++;
        [self award:100];
        [self after:0.9 run:^{ [self nextRound]; }];
    } else {
        _misses++;
        [self after:1.2 run:^{ [self nextRound]; }];
    }
}

- (void)listenDone {
    [self nextRound];
}

- (void)listenFailed:(NSInteger)why {
    _note.text = @"Nothing to hear -- words only.";
    [self after:0.8 run:^{ [self nextRound]; }];
}

- (void)stopPlay {
    [_timer stop];
    [_music stopClip];
    [_listen leave];
}

@end
