// The keyboard's commands and what they run. UIApplication's keyCommands: adds them (Shortcuts.h),
// the actions are methods of a category on it, and a UIResponder one keeps the last first responder
// so the find command can focus it again.
#import <MediaPlayer/MediaPlayer.h>
#import "Core/SGCore.h"
#import "Settings/SGPageStyle.h"
#import "Headers/SPTPlayer.h"
#import "Shared/Lyrics/Lyrics.h"
#import "Shared/Navigation/Links.h"
#import "Shortcuts.h"

static __weak id sg_notedResponder;

@implementation UIResponder (SGKeyCommands)
- (void)sg_keyNoteFirstResponder:(id)responder {
    sg_notedResponder = responder;
}
@end

static UIKeyCommand *command(NSString *title, NSString *input, UIKeyModifierFlags flags, NSString *action) {
    return [UIKeyCommand commandWithTitle:title image:nil action:NSSelectorFromString(action)
                                   input:input modifierFlags:flags propertyList:nil];
}

NSArray<UIKeyCommand *> *SGKeyboardCommands(void) {
    return @[
        command(@"Play or pause", @" ", 0, @"sg_keyPlayPause:"),
        command(@"Next track", UIKeyInputRightArrow, UIKeyModifierCommand, @"sg_keyNext:"),
        command(@"Previous track", UIKeyInputLeftArrow, UIKeyModifierCommand, @"sg_keyPrevious:"),
        command(@"Volume up", UIKeyInputUpArrow, UIKeyModifierCommand, @"sg_keyVolumeUp:"),
        command(@"Volume down", UIKeyInputDownArrow, UIKeyModifierCommand, @"sg_keyVolumeDown:"),
        command(@"Lyrics", @"l", UIKeyModifierCommand, @"sg_keyLyrics:"),
        command(@"Close player", UIKeyInputEscape, 0, @"sg_keyClose:"),
        command(@"Home", @"1", UIKeyModifierCommand, @"sg_keyHome:"),
        command(@"Search", @"2", UIKeyModifierCommand, @"sg_keySearch:"),
        command(@"Library", @"3", UIKeyModifierCommand, @"sg_keyLibrary:"),
        command(@"Search field", @"f", UIKeyModifierCommand, @"sg_keyFind:"),
    ];
}

BOOL SGKeyboardAction(SEL action) {
    static NSSet<NSString *> *names;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        NSMutableSet<NSString *> *set = [NSMutableSet set];
        for (UIKeyCommand *cmd in SGKeyboardCommands()) [set addObject:NSStringFromSelector(cmd.action)];
        names = set;
    });
    return [names containsObject:NSStringFromSelector(action)];
}

#pragma mark - the player

static id<SPTPlayer> player(void) {
    return SGKaraokePlayer();
}

static UIWindow *keyWindow(void) {
    for (UIScene *scene in UIApplication.sharedApplication.connectedScenes) {
        if (![scene isKindOfClass:UIWindowScene.class]) continue;
        for (UIWindow *window in ((UIWindowScene *)scene).windows) if (window.isKeyWindow) return window;
    }
    return nil;
}

// Spotify's own volume is the system's: a volume view's slider is the only public way to set it, so
// one lives off screen and the slider is moved a step at a time.
static UISlider *volumeSlider(void) {
    static MPVolumeView *view;
    static UISlider *slider;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        view = [[MPVolumeView alloc] initWithFrame:CGRectMake(-1000, -1000, 40, 40)];
        [keyWindow() addSubview:view];
        NSMutableArray<UIView *> *stack = [NSMutableArray arrayWithObject:view];
        while (stack.count && !slider) {
            UIView *next = stack.firstObject;
            [stack removeObjectAtIndex:0];
            if ([next isKindOfClass:UISlider.class]) { slider = (UISlider *)next; break; }
            [stack addObjectsFromArray:next.subviews];
        }
    });
    return slider;
}

static void adjustVolume(float delta) {
    UISlider *slider = volumeSlider();
    if (!slider) return;
    slider.value = MIN(1, MAX(0, slider.value + delta));
    [slider sendActionsForControlEvents:UIControlEventTouchUpInside];
}

// Opens a URI only when Spotify has a handler for it, so a shortcut never ends in its "Couldn't
// open link" alert.
static void openURI(NSString *uri) {
    NSURL *url = uri ? [NSURL URLWithString:uri] : nil;
    if (!url || SGSpotifyURIRoute(url, NULL) == SGLinkRouteNone) return;
    SGOpenSpotifyURI(url);
}

// The first text field in the page on top that can take the keyboard: a search field the find
// command focuses.
static UIView *searchField(void) {
    if ([sg_notedResponder isKindOfClass:UITextField.class] && [(UIView *)sg_notedResponder window])
        return sg_notedResponder;
    UIViewController *top = SGTopController();
    __block UIView *found = nil;
    SGForEachView(top.view, ^(UIView *view) {
        if (found || view.hidden || view.alpha < 0.01 || !view.window || !view.userInteractionEnabled) return;
        if ([view isKindOfClass:UITextField.class]) found = view;
    });
    return found;
}

@implementation UIApplication (SGKeyCommandActions)

- (void)sg_keyPlayPause:(id)sender {
    id<SPTPlayer> p = player();
    SPTPlayerState *state = p.state;
    if (state.isPaused) {
        if (!state.restrictions.disallowResuming) [p resume:nil];
    } else if (!state.restrictions.disallowPausing) {
        [p pause:nil];
    }
}

- (void)sg_keyNext:(id)sender {
    id<SPTPlayer> p = player();
    if (!p.state.restrictions.disallowSkippingToNextTrack) [p skipToNextTrackWithOptions:nil];
}

- (void)sg_keyPrevious:(id)sender {
    id<SPTPlayer> p = player();
    if (!p.state.restrictions.disallowSkippingToPreviousTrack) [p skipToPreviousTrackWithOptions:nil];
}

- (void)sg_keyVolumeUp:(id)sender { adjustVolume(0.0625); }
- (void)sg_keyVolumeDown:(id)sender { adjustVolume(-0.0625); }

- (void)sg_keyLyrics:(id)sender {
    NSURL *lyrics = [NSURL URLWithString:@"spotify:now-playing:lyrics"];
    if (SGSpotifyURIRoute(lyrics, NULL) != SGLinkRouteNone) {
        SGOpenSpotifyURI(lyrics);
        return;
    }
    openURI(@"spotify:now-playing");
}

- (void)sg_keyClose:(id)sender {
    UIViewController *presented = keyWindow().rootViewController.presentedViewController;
    if (presented) [presented dismissViewControllerAnimated:YES completion:nil];
}

- (void)sg_keyHome:(id)sender { openURI(@"spotify:home"); }
- (void)sg_keySearch:(id)sender { openURI(@"spotify:search"); }
- (void)sg_keyLibrary:(id)sender { openURI(@"spotify:collection"); }

- (void)sg_keyFind:(id)sender {
    UIView *field = searchField();
    if (field) { [field becomeFirstResponder]; return; }
    openURI(@"spotify:search");
}

@end
