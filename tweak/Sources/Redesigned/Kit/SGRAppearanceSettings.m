#import "Core/SGCore.h"
#import "Settings/SGModPage.h"
#import "Settings/SGPageStyle.h"
#import "SGRAccent.h"
#import "SGRFonts.h"
#import "SGRPalette.h"
#import "SGRTokens.h"

// The colours the Appearance card offers by name, before the picker.
static void chooseAccent(void) {
    UIViewController *top = SGTopController();
    UIAlertController *sheet = [UIAlertController alertControllerWithTitle:@"Accent colour" message:nil preferredStyle:UIAlertControllerStyleActionSheet];
    [sheet addAction:[UIAlertAction actionWithTitle:@"Pick a colour" style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) { SGRPickAccent(); }]];
    [sheet addAction:[UIAlertAction actionWithTitle:@"Apple Music's red" style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) { SGSetInt(SGRKeyAccent, 0xFA2D48); }]];
    [sheet addAction:[UIAlertAction actionWithTitle:@"Spotify's green" style:UIAlertActionStyleDestructive handler:^(UIAlertAction *action) { SGSetInt(SGRKeyAccent, -1); }]];
    [sheet addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:nil]];
    sheet.popoverPresentationController.sourceView = top.view;
    sheet.popoverPresentationController.sourceRect = CGRectMake(CGRectGetMidX(top.view.bounds), CGRectGetMidY(top.view.bounds), 0, 0);
    sheet.popoverPresentationController.permittedArrowDirections = 0;
    [top presentViewController:sheet animated:YES completion:nil];
}

// The tab bar's glass colour, stored the way Chroma stores it (#AARRGGBB) so a phone that ran
// Chroma keeps it. Alpha is part of the look, so the picker offers it.
static NSString *tabBarGlassLabel(void) {
    UIColor *color = SGRTabBarGlassColor();
    if (!color) return @"Clear";
    CGFloat r = 0, g = 0, b = 0, a = 0;
    [color getRed:&r green:&g blue:&b alpha:&a];
    return [NSString stringWithFormat:@"#%02lX%02lX%02lX%02lX",
            (long)lround(MIN(1, MAX(0, a)) * 255), (long)lround(MIN(1, MAX(0, r)) * 255),
            (long)lround(MIN(1, MAX(0, g)) * 255), (long)lround(MIN(1, MAX(0, b)) * 255)];
}

static void chooseTabBarGlass(void) {
    SGRAccentPickerPage *page = [SGRAccentPickerPage new];
    page.pickTitle = @"Tab bar glass";
    page.startColor = SGRTabBarGlassColor();
    page.withAlpha = YES;
    page.completion = ^(UIColor *color) {
        if (color) {
            CGFloat r = 0, g = 0, b = 0, a = 0;
            [color getRed:&r green:&g blue:&b alpha:&a];
            unsigned long long argb = ((unsigned long long)lround(MIN(1, MAX(0, a)) * 255) << 24)
                                    | ((unsigned long long)lround(MIN(1, MAX(0, r)) * 255) << 16)
                                    | ((unsigned long long)lround(MIN(1, MAX(0, g)) * 255) << 8)
                                    | (unsigned long long)lround(MIN(1, MAX(0, b)) * 255);
            [NSUserDefaults.standardUserDefaults setObject:[NSString stringWithFormat:@"#%08llX", argb]
                                                    forKey:SGRKeyTabBarGlassColor];
        }
        [SGTopController() dismissViewControllerAnimated:YES completion:nil];
    };
    page.modalPresentationStyle = UIModalPresentationPageSheet;
    [SGTopController() presentViewController:page animated:YES completion:nil];
}

// The redesign's rows of the Appearance card (App/Pages.m). AMOLED has no row: the redesign is always black.
NSArray<SGModRow *> *SGRAppearanceRows(void) {
    SGModRow *accent = SGStatActionRow(@"Accent colour", nil, ^NSString *{ return SGRAccentLabel(); }, ^{ chooseAccent(); });
    SGModRow *automatic = SGOptionRow(@"Accent from the cover", @"The song's artwork sets the accent", SGRKeyAccentAuto);

    SGModRow *fonts = SGPageRow(@"Font", ^UIViewController *{ return [SGRFontStorePage new]; });
    fonts.value = ^NSString *{ return SGRFontStore.shared.current.name ?: @"Spotify's"; };

    SGModRow *playing = SGSwitchRow(@"Colour from the cover", @"Tint the player from the artwork", SGRKeyPalettePlaying);
    SGModRow *list = SGSwitchRow(@"Tint list covers", @"Tint rows and tiles from their covers", SGRKeyPaletteList);

    SGModRow *glassStyle = SGChoiceRow(@"Glass style", @"The material's look", SGRKeyGlassStyle,
                                       @[@"Regular", @"Clear"], SGRGlassLookRegular);
    SGModRow *glassTint = SGChoiceRow(@"Glass tint", @"The colour the material takes", SGRKeyGlassTint,
                                      @[@"None", @"Light", @"Dark"], SGRGlassTintNone);
    SGModRow *glassTouch = SGSwitchRow(@"Glass reacts to touch", @"The material responds as you press it", SGRKeyGlassTouch);
    SGModRow *tabGlass = SGStatActionRow(@"Tab bar glass", @"The colour of the tab bar's material",
                                         ^NSString *{ return tabBarGlassLabel(); }, ^{ chooseTabBarGlass(); });

    return @[
        SGWithSymbol(accent, @"paintpalette"),
        SGWithSymbol(automatic, @"wand.and.rays"),
        SGWithSymbol(fonts, @"textformat"),
        SGWithSymbol(playing, @"circle.lefthalf.filled"),
        SGWithSymbol(list, @"square.stack"),
        SGWithSymbol(glassStyle, @"sparkles"),
        SGWithSymbol(glassTint, @"drop"),
        SGWithSymbol(glassTouch, @"hand.tap"),
        SGWithSymbol(tabGlass, @"rectangle.bottomthird.inset.filled"),
    ];
}
