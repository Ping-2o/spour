// The kana, Hangul and pinyin tables the lyrics romanizer reads (LyricsRomanize.h). Chroma keeps
// them in its binary's string table; they are copied here exactly, one space between a key and its
// value, and read into dictionaries once.
#import "LyricsRomanize.h"

// Hiragana and katakana as Hangul.
static NSString *const kKanaHangul = @"あ 아 い 이 う 우 え 에 お 오 か 카 き 키 く 쿠 け 케 こ 코 さ 사 し 시 す 스 せ 세 そ 소 た 타 ち 치 つ 츠 て 테 と 토 な 나 に 니 ぬ 누 ね 네 の 노 は 하 ひ 히 ふ 후 へ 헤 ほ 호 ま 마 み 미 む 무 め 메 も 모 や 야 ゆ 유 よ 요 ら 라 り 리 る 루 れ 레 ろ 로 わ 와 ゐ 이 ゑ 에 を 오 が 가 ぎ 기 ぐ 구 げ 게 ご 고 ざ 자 じ 지 ず 즈 ぜ 제 ぞ 조 だ 다 ぢ 지 づ 즈 で 데 ど 도 ば 바 び 비 ぶ 부 べ 베 ぼ 보 ぱ 파 ぴ 피 ぷ 푸 ぺ 페 ぽ 포 ゔ 부 ぁ 아 ぃ 이 ぅ 우 ぇ 에 ぉ 오 ゎ 와 ゕ 카 ゖ 케 ゃ 야 ゅ 유 ょ 요 きゃ 캬 きゅ 큐 きょ 쿄 ぎゃ 갸 ぎゅ 규 ぎょ 교 しゃ 샤 しゅ 슈 しょ 쇼 じゃ 쟈 じゅ 쥬 じょ 죠 ぢゃ 쟈 ぢゅ 쥬 ぢょ 죠 ちゃ 챠 ちゅ 츄 ちょ 쵸 にゃ 냐 にゅ 뉴 にょ 뇨 ひゃ 햐 ひゅ 휴 ひょ 효 びゃ 뱌 びゅ 뷰 びょ 뵤 ぴゃ 퍄 ぴゅ 퓨 ぴょ 표 みゃ 먀 みゅ 뮤 みょ 묘 りゃ 랴 りゅ 류 りょ 료 いぇ 예 うぃ 위 うぇ 웨 うぉ 워 ゔぁ 바 ゔぃ 비 ゔぇ 베 ゔぉ 보 ゔゅ 뷰 きぇ 켸 くぁ 콰 くぃ 퀴 くぇ 퀘 くぉ 쿼 ぐぁ 과 しぇ 셰 じぇ 제 ちぇ 체 つぁ 차 つぃ 치 つぇ 체 つぉ 초 てぃ 티 てゅ 튜 でぃ 디 でゅ 듀 とぅ 투 どぅ 두 ふぁ 화 ふぃ 휘 ふぇ 훼 ふぉ 훠 ふゅ 휴 にぇ 녜 ひぇ 혜 みぇ 몌 りぇ 례 ぴぇ 폐 びぇ 볘 ぎぇ 계";
// Hiragana and katakana as romaji.
static NSString *const kKanaRomaji = @"あ a い i う u え e お o か ka き ki く ku け ke こ ko さ sa し shi す su せ se そ so た ta ち chi つ tsu て te と to な na に ni ぬ nu ね ne の no は ha ひ hi ふ fu へ he ほ ho ま ma み mi む mu め me も mo や ya ゆ yu よ yo ら ra り ri る ru れ re ろ ro わ wa ゐ i ゑ e を o が ga ぎ gi ぐ gu げ ge ご go ざ za じ ji ず zu ぜ ze ぞ zo だ da ぢ ji づ zu で de ど do ば ba び bi ぶ bu べ be ぼ bo ぱ pa ぴ pi ぷ pu ぺ pe ぽ po ゔ vu ぁ a ぃ i ぅ u ぇ e ぉ o ゎ wa ゕ ka ゖ ke ゃ ya ゅ yu ょ yo きゃ kya きゅ kyu きょ kyo ぎゃ gya ぎゅ gyu ぎょ gyo しゃ sha しゅ shu しょ sho じゃ ja じゅ ju じょ jo ぢゃ ja ぢゅ ju ぢょ jo ちゃ cha ちゅ chu ちょ cho にゃ nya にゅ nyu にょ nyo ひゃ hya ひゅ hyu ひょ hyo びゃ bya びゅ byu びょ byo ぴゃ pya ぴゅ pyu ぴょ pyo みゃ mya みゅ myu みょ myo りゃ rya りゅ ryu りょ ryo いぇ ye うぃ wi うぇ we うぉ wo ゔぁ va ゔぃ vi ゔぇ ve ゔぉ vo ゔゅ vyu きぇ kye くぁ kwa くぃ kwi くぇ kwe くぉ kwo ぐぁ gwa しぇ she じぇ je ちぇ che つぁ tsa つぃ tsi つぇ tse つぉ tso てぃ ti てゅ tyu でぃ di でゅ dyu とぅ tu どぅ du ふぁ fa ふぃ fi ふぇ fe ふぉ fo ふゅ fyu にぇ nye ひぇ hye みぇ mye りぇ rye ぴぇ pye びぇ bye ぎぇ gye";
// A pinyin syllable as Hangul.
static NSString *const kPinyinHangul = @"a 아 o 오 e 어 ai 아이 ei 에이 ao 아오 ou 어우 an 안 en 언 ang 앙 eng 엉 ong 웅 i 이 ia 야 ie 예 iao 야오 iu 유 ian 옌 in 인 iang 양 ing 잉 iong 융 u 우 ua 와 uo 워 uai 와이 ui 우이 uan 완 un 운 uang 왕 ue 웨 ü 위 üe 웨 üan 위안 ün 윈";

// The pairs of a table, read once: a key and its value, space separated.
static NSDictionary<NSString *, NSString *> *SGTable(NSString *source) {
    NSMutableDictionary<NSString *, NSString *> *table = [NSMutableDictionary dictionary];
    NSArray<NSString *> *pieces = [source componentsSeparatedByString:@" "];
    for (NSUInteger i = 0; i + 1 < pieces.count; i += 2) table[pieces[i]] = pieces[i + 1];
    return table;
}

static NSDictionary<NSString *, NSString *> *KanaHangul(void) {
    static NSDictionary *table;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ table = SGTable(kKanaHangul); });
    return table;
}

static NSDictionary<NSString *, NSString *> *KanaRomaji(void) {
    static NSDictionary *table;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ table = SGTable(kKanaRomaji); });
    return table;
}

static NSDictionary<NSString *, NSString *> *PinyinHangul(void) {
    static NSDictionary *table;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ table = SGTable(kPinyinHangul); });
    return table;
}

// Katakana as the hiragana of the same sound, so one table reads both.
static NSString *Hiragana(NSString *text) {
    NSMutableString *out = [NSMutableString stringWithCapacity:text.length];
    for (NSUInteger i = 0; i < text.length; i++) {
        unichar c = [text characterAtIndex:i];
        if (c >= 0x30A1 && c <= 0x30F6) c -= 0x60;
        [out appendFormat:@"%C", c];
    }
    return out;
}

// The longest keys first, so a sound written with two characters (きゃ) wins over its first alone.
static NSUInteger LongestKey(NSDictionary<NSString *, NSString *> *table) {
    NSUInteger longest = 0;
    for (NSString *key in table) longest = MAX(longest, key.length);
    return longest;
}

static NSString *Apply(NSString *text, NSDictionary<NSString *, NSString *> *table) {
    if (!text.length || !table.count) return text;
    NSUInteger longest = LongestKey(table);
    NSMutableString *out = [NSMutableString stringWithCapacity:text.length];
    for (NSUInteger i = 0; i < text.length;) {
        NSUInteger taken = 0;
        for (NSUInteger length = MIN(longest, text.length - i); length > 0; length--) {
            NSString *key = [text substringWithRange:NSMakeRange(i, length)];
            NSString *value = table[key];
            if (!value) continue;
            [out appendString:value];
            taken = length;
            break;
        }
        if (!taken) {
            [out appendString:[text substringWithRange:NSMakeRange(i, 1)]];
            taken = 1;
        }
        i += taken;
    }
    return out;
}

NSString *SGRomajiForKana(NSString *text) {
    return Apply(Hiragana(text), KanaRomaji());
}

NSString *SGHangulForKana(NSString *text) {
    return Apply(Hiragana(text), KanaHangul());
}

// The pinyin without its tone marks, which the Hangul table has no entries for.
static NSString *PlainPinyin(NSString *pinyin) {
    return [pinyin stringByFoldingWithOptions:NSDiacriticInsensitiveSearch locale:NSLocale.currentLocale];
}

NSString *SGHangulForPinyin(NSString *pinyin) {
    NSDictionary<NSString *, NSString *> *table = PinyinHangul();
    if (!table.count || !pinyin.length) return pinyin;
    NSString *plain = PlainPinyin(pinyin).lowercaseString;
    NSUInteger longest = LongestKey(table);
    NSMutableString *out = [NSMutableString stringWithCapacity:plain.length];
    for (NSUInteger i = 0; i < plain.length;) {
        NSUInteger taken = 0;
        for (NSUInteger length = MIN(longest, plain.length - i); length > 0; length--) {
            NSString *value = table[[plain substringWithRange:NSMakeRange(i, length)]];
            if (!value) continue;
            [out appendString:value];
            taken = length;
            break;
        }
        if (!taken) {
            [out appendString:[plain substringWithRange:NSMakeRange(i, 1)]];
            taken = 1;
        }
        i += taken;
    }
    return out;
}

// Revised Romanization of Hangul: a syllable is an initial, a medial and a final, each a letter of
// the standard tables. Chroma's own Hangul table was not in the strings dump; this reads the same
// syllables the standard way.
NSString *SGRomajiForHangul(NSString *text) {
    static NSString *const initials[] = {@"g", @"kk", @"n", @"d", @"tt", @"r", @"m", @"b", @"pp", @"s",
        @"ss", @"", @"j", @"jj", @"ch", @"k", @"t", @"p", @"h"};
    static NSString *const medials[] = {@"a", @"ae", @"ya", @"yae", @"eo", @"e", @"yeo", @"ye", @"o",
        @"wa", @"wae", @"oe", @"yo", @"u", @"wo", @"we", @"wi", @"yu", @"eu", @"ui", @"i"};
    static NSString *const finals[] = {@"", @"k", @"k", @"ks", @"n", @"nj", @"nh", @"t", @"l", @"lk",
        @"lm", @"lb", @"ls", @"lt", @"lp", @"lh", @"m", @"p", @"ps", @"t", @"t", @"ng", @"t", @"t",
        @"k", @"t", @"p", @"h"};
    NSMutableString *out = [NSMutableString stringWithCapacity:text.length];
    for (NSUInteger i = 0; i < text.length; i++) {
        unichar c = [text characterAtIndex:i];
        if (c < 0xAC00 || c > 0xD7A3) {
            [out appendFormat:@"%C", c];
            continue;
        }
        NSUInteger syllable = c - 0xAC00;
        [out appendString:initials[syllable / 588]];
        [out appendString:medials[(syllable % 588) / 28]];
        [out appendString:finals[syllable % 28]];
    }
    return out;
}
