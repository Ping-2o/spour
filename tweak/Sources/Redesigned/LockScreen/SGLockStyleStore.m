// See SGLockStyleStore.h.
#import "Core/SGCore.h"
#import "Shared/LockScreen/SGLockStyle.h"
#import "SGLockStyleStore.h"

@implementation SGLockStyleStore {
    BOOL _mine;
    NSString *_query;
    NSArray<NSArray<SGLockStyle *> *> *_sections;
    NSCache<NSString *, UIImage *> *_screens;
}

- (instancetype)init {
    return [self initOnMine:NO];
}

- (instancetype)initOnMine:(BOOL)mine {
    if ((self = [super initWithStyle:UITableViewStyleInsetGrouped])) {
        _mine = mine;
        _screens = [NSCache new];
        _screens.countLimit = 40;
    }
    return self;
}

- (void)setStartingQuery:(NSString *)query {
    _query = query;
    [self load];
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = _mine ? @"My lock screen styles" : @"Lock screen styles";
    [self.tableView registerClass:UITableViewCell.class forCellReuseIdentifier:@"style"];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(load) name:SGLockStyleLibraryDidChange object:nil];
    [self load];
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

- (void)takeCached {
    [_screens removeAllObjects];
    [self.tableView reloadData];
}

- (void)load {
    NSMutableArray *builtin = [NSMutableArray array], *downloaded = [NSMutableArray array];
    for (SGLockStyle *style in SGLockStyleLibrary()) {
        if (_query.length && !([style.name localizedCaseInsensitiveContainsString:_query] || [style.author localizedCaseInsensitiveContainsString:_query])) continue;
        if (style.kind == 0) [builtin addObject:style];
        else if (!(_mine && style.kind == 0)) [downloaded addObject:style];
    }
    _sections = _mine ? @[downloaded] : @[builtin, downloaded];
    [self.tableView reloadData];
}

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView {
    return _sections.count;
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return _sections[section].count;
}

- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    if (_sections.count < 2) return nil;
    return section == 0 ? @"Built-in" : @"Downloaded";
}

- (CGFloat)tableView:(UITableView *)tableView heightForRowAtIndexPath:(NSIndexPath *)indexPath {
    return 74;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:@"style" forIndexPath:indexPath];
    SGLockStyle *style = _sections[indexPath.section][indexPath.row];
    cell.textLabel.text = style.name;
    cell.detailTextLabel.text = style.author.length ? style.author : @"spoti.pw";
    cell.accessoryType = [[NSUserDefaults.standardUserDefaults stringForKey:SGKeyLockStyle] isEqualToString:style.styleId] ? UITableViewCellAccessoryCheckmark : UITableViewCellAccessoryNone;
    UIImage *thumb = [_screens objectForKey:style.styleId];
    if (!thumb) {
        thumb = SGLockStyleThumbnail(style, CGSizeMake(46, 92), nil);
        if (thumb) [_screens setObject:thumb forKey:style.styleId];
    }
    cell.imageView.image = thumb;
    cell.imageView.contentMode = UIViewContentModeScaleAspectFill;
    cell.imageView.clipsToBounds = YES;
    cell.imageView.layer.cornerRadius = 8;
    return cell;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    SGLockStyle *style = _sections[indexPath.section][indexPath.row];
    [NSUserDefaults.standardUserDefaults setObject:style.styleId forKey:SGKeyLockStyle];
    [NSNotificationCenter.defaultCenter postNotificationName:SGLockStyleLibraryDidChange object:style];
    [self.tableView reloadData];
}

@end
