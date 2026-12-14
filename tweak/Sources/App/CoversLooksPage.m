#import "Core/SGCore.h"
#import "Settings/SGModPage.h"
#import "Redesigned/Kit/SGRCoverKit.h"
#import "Redesigned/Kit/SGRLookKit.h"
#import "Redesigned/Kit/SGRLogoKit.h"
#import "Redesigned/Kit/SGRThemeKit.h"
#import "Redesigned/Kit/SGRPalette.h"
#import "CoversLooksPage.h"

static NSString *storedString(NSString *key) {
    NSString *value = [NSUserDefaults.standardUserDefaults stringForKey:key];
    return value.length ? value : @"Automatic";
}

static SGModRow *noteRow(NSString *title, NSString *key) {
    SGModRow *row = SGStatRow(title, ^NSString *{ return storedString(key); });
    row.refreshOn = SGRLooksChangedNotification;
    return row;
}

UIViewController *SGRCoversLooksSettingsPage(void) {
    SGMigrateKey(SGRKeyLogoShaderWas, SGRKeyLogoShader);
    SGMigrateKey(SGRKeyLogoEditorWas, SGRKeyLogoEditor);
    SGMigrateKey(SGRKeyLogoEditorFitWas, SGRKeyLogoEditorFit);
    NSArray<SGModSection *> *sections = @[
        SGNotedSection(@"Covers", @[
            SGOptionRow(@"Own covers", @"Use the covers you add instead of Spotify's", SGRKeyCoverOwn),
            SGOptionRow(@"Share my covers", @"Keep your covers for other people to pick", SGRKeyCoverOwnShares),
            SGOptionRow(@"Cover rules", @"Show the rules before a cover is shared", SGRKeyCoverOwnRules),
            SGChoiceRow(@"Cover source", @"Where a page's cover comes from", SGRKeyCoverPicks,
                        @[@"Spotify's", @"Mine", @"Community"], 0),
            noteRow(@"Cover pick names", SGRKeyCoverPickNames),
            noteRow(@"Cover switches", SGRKeyCoverSwitches),
            noteRow(@"Cover choices account", SGRKeyCoverChoicesAccount),
        ], @"Covers are kept on this phone; there is no community server in this build."),
        SGNotedSection(@"Looks", @[
            SGOptionRow(@"Custom looks", @"Draw a look of your own over a page's cover", SGRKeyLookCustom),
            SGOptionRow(@"Share my looks", @"Keep your looks for other people to pick", SGRKeyLookOwnShares),
            SGChoiceRow(@"Look source", @"Where a page's look comes from", SGRKeyLookPicks,
                        @[@"Spotify's", @"Mine", @"Community"], 0),
            noteRow(@"Look switches", SGRKeyLookSwitches),
            noteRow(@"Look choices account", SGRKeyLookChoicesAccount),
            noteRow(@"Last look change", @"spotifyglass.redesign.look.lastChanged"),
        ], @"Looks are saved under Application Support/Spour/Looks. A server, when there is one, is asked through SGRLookService's handler."),
        SGNotedSection(@"Logos", @[
            SGOptionRow(@"Own logos", @"Use the logos you add instead of Spotify's", SGRKeyLogoOwn),
            SGOptionRow(@"Share my logos", @"Keep your logos for other people to pick", SGRKeyLogoOwnShares),
            SGOptionRow(@"Logo rules", @"Show the rules before a logo is shared", SGRKeyLogoOwnRules),
            SGChoiceRow(@"Logo source", @"Where a page's logo comes from", SGRKeyLogoPicks,
                        @[@"Spotify's", @"Mine", @"Community"], 0),
            SGOptionRow(@"Logo shader", @"Draw logos through a shader", SGRKeyLogoShader),
            SGChoiceRow(@"Logo editor", @"What the logo editor opens on", SGRKeyLogoEditor,
                        @[@"Simple", @"Shader", @"Own shader"], 0),
            SGOptionRow(@"Fit logo to cover", @"Scale the logo to the cover it sits on", SGRKeyLogoEditorFit),
        ], @"Logos are kept on this phone; there is no community server in this build."),
        SGNotedSection(@"Themes", @[
            SGOptionRow(@"Themes", @"Use a theme of your own", SGRKeyTheme),
            SGOptionRow(@"Themes Lab", @"The experimental theme controls", SGRKeyThemesLab),
            SGOptionRow(@"Theme library", @"Keep themes to pick between", SGRKeyThemesLibrary),
            SGOptionRow(@"Palette from cover", @"Take a page's colours from its cover", SGRKeyPalette),
            SGOptionRow(@"Palette in lists", @"Tint list rows with their cover", SGRKeyPaletteList),
            SGOptionRow(@"Palette in the player", @"Tint the player with its cover", SGRKeyPalettePlaying),
            SGOptionRow(@"Page looks", @"Each page's own look", SGRKeyPageLooks),
        ], @"Themes are saved in Mod Settings and drawn from the cover's palette."),
    ];
    return [[SGModPage alloc] initWithTitle:@"Covers & looks"
                                      intro:@"The covers and looks of the redesigned pages. Changes apply the next time a cover or look sheet opens."
                                   sections:sections footer:nil];
}
