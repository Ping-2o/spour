// See SGLockStylePicker.h.
#import "Core/SGCore.h"
#import "Shared/LockScreen/SGLockStyle.h"
#import "SGLockStylePicker.h"
#import "SGLockStylePreviewView.h"
#import "SGLockStyleRows.h"

@implementation SGLockStylePicker {
    SGLockStylePreviewView *_preview;
}

- (instancetype)init {
    if ((self = [super initWithTitle:@"Lock screen" intro:@"A style draws the lyrics, the cover and the clock on the lock screen. The preview here follows the one picked." sections:@[
            SGSection(@"Style", SGLockStyleRows()),
         ] footer:nil])) {
    }
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    _preview = [[SGLockStylePreviewView alloc] initWithFrame:CGRectMake(0, 0, self.tableView.bounds.size.width, 420)];
    self.tableView.tableHeaderView = _preview;
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(changed) name:SGLockStyleLibraryDidChange object:nil];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(changed) name:UIApplicationDidBecomeActiveNotification object:nil];
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [_preview showSoon];
}

- (void)changed {
    [_preview showSoon];
}

@end

UIViewController *SGLockStyleSettingsPage(void) {
    return [[SGLockStylePicker alloc] init];
}
