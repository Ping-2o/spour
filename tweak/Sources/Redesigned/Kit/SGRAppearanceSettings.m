#import "Core/SGCore.h"
#import "Settings/SGModPage.h"
#import "Settings/SGPageStyle.h"
#import "SGRAccent.h"
#import "SGRFonts.h"
#import "SGRPalette.h"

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

// The redesign's rows of the Appearance card (App/Pages.m). AMOLED has no row: the redesign is always black.
NSArray<SGModRow *> *SGRAppearanceRows(void) {
    SGModRow *accent = SGStatActionRow(@"Accent colour", nil, ^NSString *{ return SGRAccentLabel(); }, ^{ chooseAccent(); });
    SGModRow *automatic = SGOptionRow(@"Accent from the cover", @"The song's artwork sets the accent", SGRKeyAccentAuto);

    SGModRow *fonts = SGPageRow(@"Font", ^UIViewController *{ return [SGRFontStorePage new]; });
    fonts.value = ^NSString *{ return SGRFontStore.shared.current.name ?: @"Spotify's"; };

    SGModRow *playing = SGSwitchRow(@"Colour from the cover", @"Tint the player from the artwork", SGRKeyPalettePlaying);
    SGModRow *list = SGSwitchRow(@"Tint list covers", @"Tint rows and tiles from their covers", SGRKeyPaletteList);

    return @[
        SGWithSymbol(accent, @"paintpalette"),
        SGWithSymbol(automatic, @"wand.and.rays"),
        SGWithSymbol(fonts, @"textformat"),
        SGWithSymbol(playing, @"circle.lefthalf.filled"),
        SGWithSymbol(list, @"square.stack"),
    ];
}
