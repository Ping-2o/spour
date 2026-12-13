// Search redesign: its page in Mod Settings. The master switch is the redesign of the results; the
// rest are parts of it, each read where it is used, so one can be turned off without the others.
#import "Core/SGCore.h"
#import "Settings/SGModPage.h"
#import "Search.h"

UIViewController *SGRSearchSettingsPage(void) {
    NSArray<SGModSection *> *sections = @[
        SGNotedSection(@"Search", @[
            SGSwitchRow(@"Redesigned search results", @"The Search tab and its results, restyled", SGRKeySearchResults),
            SGSwitchRow(@"Top result card", @"The best result as one card", SGRKeySearchTopCard),
            SGSwitchRow(@"Top result colour", @"The colour behind Search follows the top result", SGRKeySearchHighlight),
            SGSwitchRow(@"Ambient glow", @"The colour glows at the edges of the page", SGRKeySearchAmbient),
            SGSwitchRow(@"Suggestions", @"What to type next, under the field", SGRKeySearchSuggestions),
            SGSwitchRow(@"Completion in the search field", @"The rest of a query, accepted with the arrow", SGRKeySearchInlineCompletion),
            SGSwitchRow(@"Recent searches", @"What was searched before, and a button that clears it", SGRKeySearchRecents),
            SGSwitchRow(@"Add button on rows", @"Save a result to the library from its row", SGRKeySearchAddButton),
            SGSwitchRow(@"Filter lens", @"The filter chips as one lens", SGRKeySearchLensFilter),
            SGSwitchRow(@"Short video carousels", @"The watch feeds on the Search tab", SGRKeySearchShowVideos),
            SGSwitchRow(@"Detach results", @"Let the results page keep its own scroll", SGRKeySearchDetach),
            SGSwitchRow(@"Close the gap", @"Move the cards up under the sections that collapse", SGRKeySearchGap),
        ], @"Changes apply after you restart Spotify."),
    ];
    return [[SGModPage alloc] initWithTitle:@"Search" intro:nil sections:sections footer:nil];
}
