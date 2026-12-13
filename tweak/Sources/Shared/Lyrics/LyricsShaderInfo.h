// A lyrics shader as the store lists it: its identity and author, its manifest (which holds its
// parameters and images), what is wrong with it if anything, and the view it is being drawn in.
#import <UIKit/UIKit.h>
#import "LyricsDocument.h"

@interface SGLyricsShaderInfo : NSObject
@property (nonatomic, copy) NSString *identifier, *name, *author, *version, *summary;
@property (nonatomic) NSInteger kind;
@property (nonatomic, strong) SGLyrManifest *manifest;
@property (nonatomic, copy) NSString *damage;   // why it cannot be drawn, nil when it can
@property (nonatomic, copy) NSString *owner;
@property (nonatomic) BOOL background;
@property (nonatomic) NSInteger thumbTake;
@property (nonatomic, copy) NSString *heldSource;
// Read off the manifest, and the damage as a problem to show.
@property (nonatomic, readonly) NSArray<SGLyrParam *> *params;
@property (nonatomic, readonly) NSArray *images;
@property (nonatomic, readonly) NSString *problem;
@end

// A shader view as handed out while it is being built.
@interface SGLyricsShaderTicket : NSObject
@property (nonatomic, strong) UIView *view;
@end
