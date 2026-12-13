#import "SGLanguage.h"
#import "Core/SGPrefs.h"

NSNotificationName const SGLanguageChangedNotification = @"spotifyglass.language.changed.notification";

@implementation SGLanguageInfo
@end

// The one table this build carries: Chroma's keys and the English lines the binary keeps beside
// them. Only the lines the App language page uses are here; a key not in the table falls back to
// itself, so a page can use any key before its line is recovered.
static NSDictionary<NSString *, NSString *> *SGEnglishTable(void) {
    static NSDictionary<NSString *, NSString *> *table;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        table = @{
            @"language.settings.title": @"App language",
            @"language.settings.automatic.title": @"Automatic",
            @"language.settings.automatic.subtitle": @"Spotify's language: %@",
            @"language.settings.progress.label": @"%ld%% translated",
            @"language.settings.machine.label": @"Machine translated",
            @"language.settings.pseudo.title": @"Pseudo-language",
            @"language.settings.pseudo.subtitle": @"Every text accented and longer, to find untranslated or cut-off text",
            @"language.settings.help.title": @"Help translate",
            @"language.settings.help.subtitle": @"Improve the %@ translation on chroma.pw",
            @"language.settings.help_new.subtitle": @"Translate Chroma into your language on chroma.pw",
            @"language.settings.languages.footer": @"Chroma's own text is translated by its community. Spotify's text follows Spotify's language. A new language shows after Spotify restarts.",
            @"language.settings.updates.footer": @"Corrections from chroma.pw also arrive by themselves in the background and show after Spotify restarts.",
            @"language.settings.updates.subtitle": @"Downloaded %@",
            @"language.settings.updates.title": @"Check for updates",
            @"language.settings.updates.current.label": @"Up to date",
            @"language.update.alert.title": @"Translation updated",
            @"language.update.alert.message": @"The new text shows after Spotify restarts.",
            @"language.update.alert.later.button": @"Restart",
        };
    });
    return table;
}

// The languages the binary names, in its own order: the codes stand together in __cstring
// ("vi\0it\0Italiano\0fr\0de\0Deutsch\0…") and the names that are not ASCII are UTF-16 literals in
// __ustring, in the same order (Tiếng Việt, Français, Español, 简体中文, 한국어, Português (Brasil),
// Čeština, Română, Русский). English is the source.
static const struct { const char *code, *native; } SGNamedLanguages[] = {
    { "en", "English" },
    { "vi", "Tiếng Việt" },
    { "it", "Italiano" },
    { "fr", "Français" },
    { "de", "Deutsch" },
    { "es", "Español" },
    { "nl", "Nederlands" },
    { "zh-Hans", "简体中文" },
    { "ko", "한국어" },
    { "pt-BR", "Português (Brasil)" },
    { "cs", "Čeština" },
    { "pl", "Polski" },
    { "ro", "Română" },
    { "ru", "Русский" },
};

// The English names the binary keeps, for the languages whose system name differs from the one it
// shows: Vietnamese, Italian, French, German, Spanish, Dutch, Chinese (Simplified), Korean,
// Portuguese (Brazil). The rest come from the system.
static NSDictionary<NSString *, NSString *> *SGEnglishNames(void) {
    static NSDictionary<NSString *, NSString *> *names;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        names = @{
            @"vi": @"Vietnamese",
            @"it": @"Italian",
            @"fr": @"French",
            @"de": @"German",
            @"es": @"Spanish",
            @"nl": @"Dutch",
            @"zh-Hans": @"Chinese (Simplified)",
            @"ko": @"Korean",
            @"pt-BR": @"Portuguese (Brazil)",
        };
    });
    return names;
}

static NSString *SGSystemNameForCode(NSString *code) {
    NSString *name = [[NSLocale localeWithLocaleIdentifier:@"en"] localizedStringForLanguageCode:code];
    return name.length ? name : code;
}

static NSArray<SGLanguageInfo *> *SGCatalog(void) {
    static NSArray<SGLanguageInfo *> *catalog;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        NSMutableArray<SGLanguageInfo *> *languages = [NSMutableArray array];
        NSUInteger count = sizeof(SGNamedLanguages) / sizeof(SGNamedLanguages[0]);
        for (NSUInteger i = 0; i < count; i++) {
            SGLanguageInfo *info = [SGLanguageInfo new];
            info.code = @(SGNamedLanguages[i].code);
            info.nativeName = @(SGNamedLanguages[i].native);
            info.name = SGEnglishNames()[info.code] ?: SGSystemNameForCode(info.code);
            // Only English's text is in the binary; the rest arrive as packs from chroma.pw.
            info.percent = [info.code isEqualToString:@"en"] ? 100 : 0;
            info.machine = NO;
            info.credits = @[];
            [languages addObject:info];
        }
        catalog = languages;
    });
    return catalog;
}

NSArray<SGLanguageInfo *> *SGLanguages(void) {
    return SGCatalog();
}

static SGLanguageInfo *SGInfoForCode(NSString *code) {
    for (SGLanguageInfo *info in SGCatalog()) if ([info.code isEqualToString:code]) return info;
    return nil;
}

SGLanguageInfo *SGLanguageAutomatic(void) {
    // The iPhone's language, longest match first, so zh-Hans-CN finds zh-Hans and en-US finds en.
    for (NSString *preferred in NSLocale.preferredLanguages) {
        NSArray<NSString *> *parts = [preferred componentsSeparatedByString:@"-"];
        for (NSUInteger length = parts.count; length > 0; length--) {
            NSString *code = [[parts subarrayWithRange:NSMakeRange(0, length)] componentsJoinedByString:@"-"];
            SGLanguageInfo *info = SGInfoForCode(code);
            if (info) return info;
        }
    }
    return SGInfoForCode(@"en");
}

SGLanguageInfo *SGLanguageCurrent(void) {
    NSString *stored = [NSUserDefaults.standardUserDefaults stringForKey:SGKeyLanguage];
    if (stored.length) {
        SGLanguageInfo *info = SGInfoForCode(stored);
        if (info) return info;
    }
    return SGLanguageAutomatic();
}

// Each language's table by code. Chroma downloads one from chroma.pw; the binary holds English
// alone, so any other pick falls back to it. A pack would be added under its code here.
static NSDictionary<NSString *, NSDictionary<NSString *, NSString *> *> *SGTables(void) {
    static NSDictionary<NSString *, NSDictionary<NSString *, NSString *> *> *tables;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ tables = @{ @"en": SGEnglishTable() }; });
    return tables;
}

NSString *SGLocalized(NSString *key) {
    NSString *value = SGTables()[SGLanguageCurrent().code][key];
    if (!value) value = SGEnglishTable()[key];
    return value ?: key;
}
