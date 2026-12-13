#import "Core/SGCore.h"
#import "Settings/SGPageStyle.h"
#import "Redesigned/Kit/SGRKit.h"
#import "Shared/Player/SpeedPitch.h"
#import "PlayerSpeedPanel.h"

static const CGFloat kPanelWidth = 320;

@implementation SGRSpeedPitchPanel {
    UIView *_panel;
}

+ (void)presentFromBar:(UIView *)bar {
    UIViewController *top = SGTopController();
    if (!bar || !top) return;
    SGRSpeedPitchPanel *panel = [SGRSpeedPitchPanel new];
    panel.modalPresentationStyle = UIModalPresentationPopover;
    UIPopoverPresentationController *popover = panel.popoverPresentationController;
    popover.sourceView = bar;
    popover.sourceRect = bar.bounds;
    popover.permittedArrowDirections = UIPopoverArrowDirectionAny;
    popover.delegate = panel;
    [top presentViewController:panel animated:YES completion:nil];
}

- (instancetype)init {
    self = [super initWithNibName:nil bundle:nil];
    if (!self) return nil;
    self.overrideUserInterfaceStyle = UIUserInterfaceStyleDark;
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = SGRNeutralField();
    _panel = SGSpeedPitchPanelMake();
    [self.view addSubview:_panel];
    [self fit];
}

- (void)fit {
    CGSize size = CGSizeMake(kPanelWidth, SGSpeedPitchPanelHeight());
    self.preferredContentSize = size;
    self.view.frame = CGRectMake(0, 0, size.width, size.height);
    _panel.frame = self.view.bounds;
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    _panel.frame = self.view.bounds;
}

- (UIModalPresentationStyle)adaptivePresentationStyleForPresentationController:(UIPresentationController *)controller traitCollection:(UITraitCollection *)traitCollection {
    return UIModalPresentationNone;
}

- (UIModalPresentationStyle)adaptivePresentationStyleForPresentationController:(UIPresentationController *)controller {
    return UIModalPresentationNone;
}
@end
