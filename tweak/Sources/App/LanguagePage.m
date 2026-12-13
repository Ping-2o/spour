// Mod Settings > App language: which language the mod's own text is in, the languages Chroma can
// show it in with each one's share of the text, and a restart to apply a pick.
//
// The list is Chroma's page (SGLanguagePageController) over this port's table (Shared/Language):
// Automatic follows Spotify, English is the text the binary carries, and every other language is
// listed by its own name with what part of the text it has. A language pack is downloaded from
// chroma.pw, so a pick takes effect when Spotify starts again.
#import "Core/SGCore.h"
#import "Settings/SGModPage.h"
#import "Settings/SGRestartPill.h"
#import "Shared/Language/SGLanguage.h"
#import "App/Pages.h"

// What is stored, "" when nothing is (Automatic).
static NSString *SGStoredLanguageCode(void) {
    return [NSUserDefaults.standardUserDefaults stringForKey:SGKeyLanguage] ?: @"";
}

@interface SGLanguagePageController : SGModPage
@end

@implementation SGLanguagePageController

- (instancetype)init {
    NSMutableArray<SGModRow *> *rows = [NSMutableArray array];

    SGModRow *automatic = SGActionRow(SGLocalized(@"language.settings.automatic.title"),
        [NSString stringWithFormat:SGLocalized(@"language.settings.automatic.subtitle"), SGLanguageAutomatic().nativeName],
        ^{ [self choose:@""]; });
    automatic.value = ^{ return SGStoredLanguageCode().length ? @"" : @"✓"; };
    automatic.refreshOn = SGLanguageChangedNotification;
    [rows addObject:automatic];

    for (SGLanguageInfo *info in SGLanguages()) {
        NSString *code = info.code;
        SGModRow *row = SGActionRow(info.nativeName,
            info.machine ? SGLocalized(@"language.settings.machine.label") : nil,
            ^{ [self choose:code]; });
        row.value = ^{
            NSString *share = [NSString stringWithFormat:SGLocalized(@"language.settings.progress.label"), (long)info.percent];
            return [SGStoredLanguageCode() isEqualToString:code] ? [@"✓ " stringByAppendingString:share] : share;
        };
        row.refreshOn = SGLanguageChangedNotification;
        [rows addObject:row];
    }

    SGModSection *languages = SGNotedSection(nil, rows, SGLocalized(@"language.settings.languages.footer"));
    SGModSection *help = SGSection(nil, @[
        SGWithSymbol(SGLinkRow(SGLocalized(@"language.settings.help.title"),
            SGLocalized(@"language.settings.help_new.subtitle"), @"https://chroma.pw/translate"), @"globe"),
    ]);
    return [super initWithTitle:SGLocalized(@"language.settings.title") intro:nil sections:@[languages, help] footer:nil];
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(languagesChanged)
                                               name:SGLanguageChangedNotification object:nil];
}

- (void)viewDidDisappear:(BOOL)animated {
    [super viewDidDisappear:animated];
    [NSNotificationCenter.defaultCenter removeObserver:self name:SGLanguageChangedNotification object:nil];
}

- (void)languagesChanged {
    [self.tableView reloadData];
}

// "" is Automatic: Spotify's own language, which the iPhone's sets.
- (void)choose:(NSString *)code {
    [NSUserDefaults.standardUserDefaults setObject:code ?: @"" forKey:SGKeyLanguage];
    [NSNotificationCenter.defaultCenter postNotificationName:SGLanguageChangedNotification object:nil];
    SGRestartOffer(SGLocalized(@"language.update.alert.message"), SGLocalized(@"language.settings.languages.footer"));
}

@end

UIViewController *SGLanguageSettingsPage(void) {
    return [[SGLanguagePageController alloc] init];
}
