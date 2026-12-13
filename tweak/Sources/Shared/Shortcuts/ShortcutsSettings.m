// The Keyboard page (App/ModSettings.x links it from the root): the switch, and every shortcut with
// the keys that run it, as the commands in KeyboardShortcuts.m define them.
#import "Core/SGCore.h"
#import "Settings/SGModPage.h"
#import "Shortcuts.h"

static SGModRow *shortcutRow(NSString *title, NSString *keys) {
    return SGStatRow(title, ^NSString *{ return keys; });
}

UIViewController *SGKeyboardSettingsPage(void) {
    SGModRow *on = SGOptionRow(@"Keyboard shortcuts", @"A hardware keyboard on iPad plays, skips and moves between the tabs.", SGKeyKeyboardShortcuts);
    return [[SGModPage alloc] initWithTitle:@"Keyboard" intro:nil sections:@[
        SGSection(nil, @[on]),
        SGSection(@"Playback", @[
            shortcutRow(@"Play or pause", @"Space"),
            shortcutRow(@"Next track", @"⌘→"),
            shortcutRow(@"Previous track", @"⌘←"),
            shortcutRow(@"Volume up", @"⌘↑"),
            shortcutRow(@"Volume down", @"⌘↓"),
            shortcutRow(@"Lyrics", @"⌘L"),
            shortcutRow(@"Close player", @"Esc"),
        ]),
        SGSection(@"Browse", @[
            shortcutRow(@"Home", @"⌘1"),
            shortcutRow(@"Search", @"⌘2"),
            shortcutRow(@"Library", @"⌘3"),
            shortcutRow(@"Search field", @"⌘F"),
        ]),
    ] footer:nil];
}

NSString *SGKeyboardShortcutsSummary(void) {
    return SGFlag(SGKeyKeyboardShortcuts, NO) ? @"On" : @"Off";
}
