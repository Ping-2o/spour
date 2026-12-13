// The mod's own text in another language (Mod Settings > App language), under either look.
//
// Chroma's text is looked up by a localization key, never written into a page directly: SGLocalized
// returns the key's line in the language picked, and the English one when that language has none.
// The binary carries the keys and the English lines; the other languages are downloaded from
// chroma.pw, so a language's completeness is what part of the keyed text it has (SGLanguageInfo).
// This port carries English alone: the 13 other languages Chroma names are listed with their own
// names, each at 0%, and a pack that fills their table would show them translated.
//
//     SGLanguage.h/.m   the string table, SGLocalized, and the languages the binary names
//     App/LanguagePage.m the App language page: automatic, English and each language with its share
//
// Threading: main thread only.
#import <Foundation/Foundation.h>

// Which language the mod's text is in: "" or unset follows Spotify (the iPhone's language, which
// Spotify follows), otherwise an ISO code such as "ru". Read at launch, like every switch.
#define SGKeyLanguage @"spotifyglass.language"

// Posted when the language is picked, so a page open on it reads its rows out again.
extern NSNotificationName const SGLanguageChangedNotification;

// One language Chroma can show its text in.
@interface SGLanguageInfo : NSObject
@property (nonatomic, copy) NSString *code;         // "ru", "zh-Hans", "pt-BR"
@property (nonatomic, copy) NSString *name;         // its name in English ("Russian")
@property (nonatomic, copy) NSString *nativeName;   // its name in itself ("Русский")
@property (nonatomic, copy) NSString *revision;     // the translation's version, nil when none is here
@property (nonatomic) BOOL machine;                 // the text came from a machine, not people
@property (nonatomic) NSInteger percent;            // how much of the keyed text it has, 0...100
@property (nonatomic, copy) NSArray<NSString *> *credits;   // the people who translated it
@end

// Every language Chroma knows, English first, each with what this build holds of it.
NSArray<SGLanguageInfo *> *SGLanguages(void);

// The language in use now: the one stored, or the iPhone's when none is.
SGLanguageInfo *SGLanguageCurrent(void);

// The language the iPhone's own language picks, English when it is not one Chroma translates: what
// the Automatic row follows.
SGLanguageInfo *SGLanguageAutomatic(void);

// The line for one of Chroma's localization keys in the language in use, English when it has none,
// and the key itself when nothing does.
NSString *SGLocalized(NSString *key);
