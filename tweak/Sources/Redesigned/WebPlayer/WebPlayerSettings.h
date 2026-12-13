// Web player: Mod Settings' page for it, and the row that opens it from Player (App/Pages.m). The
// page draws the phone preview and the link card as its table header, and the switches of
// WebPlayer.h as rows under it.
//
// Chroma's page is the "Web Player" one: Web Player, Copy link, Share link, New link, Layout,
// Lyrics text size, Up Next, Background, Who can open and Who can control.
//
// Threading: main thread only.
#import <UIKit/UIKit.h>
#import "Settings/SGModPage.h"

UIViewController *SGWebPlayerSettingsPage(void);
// The row that opens the page, for the Player page.
SGModRow *SGWebPlayerSettingsRow(void);
