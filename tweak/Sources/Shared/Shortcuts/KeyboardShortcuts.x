// Adds the keyboard's commands to the app's own while the switch is on: UIApplication's
// keyCommands: (what the hardware keyboard answers), canPerformAction:withSender: (so the actions and
// their menu items are enabled), and its command menu (a Keyboard menu). A responder that becomes
// first is noted, for the find command.
#import <UIKit/UIKit.h>
#import "Core/SGCore.h"
#import "Shortcuts.h"

%hook UIApplication

- (NSArray<UIKeyCommand *> *)keyCommands {
    NSArray<UIKeyCommand *> *own = %orig;
    if (!SGFlag(SGKeyKeyboardShortcuts, NO)) return own;
    return [own arrayByAddingObjectsFromArray:SGKeyboardCommands()] ?: SGKeyboardCommands();
}

- (BOOL)canPerformAction:(SEL)action withSender:(id)sender {
    if (SGFlag(SGKeyKeyboardShortcuts, NO) && SGKeyboardAction(action)) return YES;
    return %orig;
}

- (void)buildMenuWithBuilder:(id<UIMenuBuilder>)builder {
    %orig;
    if (!SGFlag(SGKeyKeyboardShortcuts, NO)) return;
    if (![(id)builder respondsToSelector:@selector(insertChildMenu:atEndOfMenuForIdentifier:)]) return;
    UIMenu *menu = [UIMenu menuWithTitle:@"Keyboard" image:nil identifier:@"sg.keyboard"
                                options:0 children:SGKeyboardCommands()];
    [builder insertChildMenu:menu atEndOfMenuForIdentifier:UIMenuApplication];
}

%end

%hook UIResponder

- (BOOL)becomeFirstResponder {
    BOOL became = %orig;
    if (became) [self sg_keyNoteFirstResponder:self];
    return became;
}

%end

%ctor {
    %init;
}
