// Chroma's SGRHomePicture (01-core-dylib-members.md): a view that carries one Home section's
// identity - the root's kind, its identifier and normalised key, its heading and whether it is
// still a placeholder - and reads it out of a section cell. HomeSections.x does the same reading
// through SGRHomeSectionReader (HomeReader.h); this is the view form Chroma exposes it as.
//
// The binary's own class metadata lists SGRHomePicture as a plain UIView with no ivars and one
// touchesBegan: override: the property and helper list in the member dump sits next to the Swift
// SGRHomeSectionInfo class and is that class's, which spour already has. The surface below is the
// dump's list, built on the reader, and touchesBegan: is left to UIView since its body cannot be
// recovered without disassembly.
#import <UIKit/UIKit.h>

@interface SGRHomePicture : UIView
@property (nonatomic, copy) NSString *kind;
@property (nonatomic, copy) NSString *sectionID;
@property (nonatomic, copy) NSString *key;
@property (nonatomic, copy) NSString *label;
@property (nonatomic) BOOL placeholder;
// The picture of a section cell's content, or nil when the cell holds no section root yet.
+ (instancetype)readContent:(UIView *)cell;
// "Section.TopPicks" or "Top Picks" -> "toppicks".
+ (NSString *)keyOfSectionID:(NSString *)sectionID;
// The artist line of a card: the smallest label with text in it.
+ (NSString *)artistOfCard:(UIView *)card;
@end
