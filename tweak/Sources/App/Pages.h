// The pages of Mod Settings that bring the layers together: what each look offers is its own
// (Shared/, Native/, Redesigned/), and which of it a page shows is decided here, from the stored
// Redesigned UI switch, so a page opened after flipping it shows what the restart will bring.
#import <UIKit/UIKit.h>

@class SGModSection;

// Redesigned UI, the one switch between the two looks, and what its ⓘ reads out.
void SGSetRedesignedUI(BOOL on);
extern NSString *const SGRedesignedUIInfo;

SGModSection *SGAppearanceSection(void);   // the Appearance card at the top of Mod Settings
UIViewController *SGPlayerSettingsPage(void);
UIViewController *SGAmbientSettingsPage(void);   // the ambient switches, downloads and the mixer
UIViewController *SGLyricsSettingsPage(void);  // its sources in either look, and the redesign's display
UIViewController *SGNavbarPage(void);       // the tab editor of whichever look is stored
// The mod's own text in the language picked (Shared/Language), and the page that picks it.
UIViewController *SGLanguageSettingsPage(void);
// The redesign's cover and look settings (Redesigned/Kit/SGRCoverKit.h, SGRLookKit.h).
UIViewController *SGRCoversLooksSettingsPage(void);
