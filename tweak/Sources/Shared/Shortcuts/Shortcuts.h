// Keyboard shortcuts (Mod Settings > Keyboard), under either look: a hardware keyboard on iPad
// plays, skips, changes the volume, opens the lyrics or closes the player, and jumps to Home, Search
// or Your Library, the way the Music app does. Spotify draws no screen of its own for them.
//
//     KeyboardShortcuts.x    hooks UIApplication's keyCommands, canPerformAction: and menu
//     KeyboardShortcuts.m    the commands, and the actions they run
//     ShortcutsSettings.m   its page, opened from the root of Mod Settings
//     AppShortcuts.swift    the Siri and Shortcuts actions, the intents in Shared/LiveActivity
//
// The switch is read at launch, like every other one; the commands are added to the app's own.
#import <UIKit/UIKit.h>

#define SGKeyKeyboardShortcuts @"spotifyglass.keyboardShortcuts"

// The commands the keyboard adds to UIApplication's own, and whether `action` is one of theirs (for
// canPerformAction: withSender: and the menu items).
NSArray<UIKeyCommand *> *SGKeyboardCommands(void);
BOOL SGKeyboardAction(SEL action);

// The Keyboard page: the switch and every shortcut with its keys.
UIViewController *SGKeyboardSettingsPage(void);
// Beside the root's chevron: On or Off.
NSString *SGKeyboardShortcutsSummary(void);

@interface UIResponder (SGKeyCommands)
// Keeps the responder that last became first, weakly, so the find command can focus it again.
- (void)sg_keyNoteFirstResponder:(id)responder;
@end

@interface UIApplication (SGKeyCommandActions)
- (void)sg_keyPlayPause:(id)sender;
- (void)sg_keyNext:(id)sender;
- (void)sg_keyPrevious:(id)sender;
- (void)sg_keyVolumeUp:(id)sender;
- (void)sg_keyVolumeDown:(id)sender;
- (void)sg_keyLyrics:(id)sender;
- (void)sg_keyClose:(id)sender;
- (void)sg_keyHome:(id)sender;
- (void)sg_keySearch:(id)sender;
- (void)sg_keyLibrary:(id)sender;
- (void)sg_keyFind:(id)sender;
@end
