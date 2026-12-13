// What a Home section cell is, read from the views Spotify put in it: its heading, the artist of its
// first card, the identifier of its root and the root's class. HomeSections.x decides what to keep by
// this rather than by class names alone, since a podcast shelf and a music shelf are the same classes.
//
// Tree (Redesigned/Home/HomeSections.x): a section is an Element_List cell whose content is an
// ElementContentView over Home_EvoPageImpl.HomeStructure, then the section's own root. The heading is
// under Components.UI.SectionHeadingHome, its title the largest label there; a card's artist line is
// the smallest label with text in the card.
#import <UIKit/UIKit.h>

@interface SGRHomeSectionInfo : NSObject
@property (nonatomic, copy) NSString *sectionID;   // the root's accessibilityIdentifier, may be empty
@property (nonatomic, copy) NSString *key;         // the identity: the identifier, else the heading, normalised
@property (nonatomic, copy) NSString *title;       // the heading's text, may be nil
@property (nonatomic, copy) NSString *artist;      // the first card's artist line, may be nil
@property (nonatomic, copy) NSString *kind;        // the root's class name, without the module
@end

@interface SGRHomeSectionReader : NSObject
// Reads a section cell. Nil when the cell holds no section root yet.
+ (SGRHomeSectionInfo *)read:(UIView *)cell;
// "Section.TopPicks" or "Top Picks" -> "toppicks": lower case, letters and digits only.
+ (NSString *)keyOfSectionID:(NSString *)sectionID;
// The artist line of a card: the smallest label with text in it.
+ (NSString *)artistOfCard:(UIView *)card;
@end
