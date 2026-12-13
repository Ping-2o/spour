// Album redesign, the cover page's parts: the classes Chroma keeps beside SGRCoverItem, SGRCoverSheet
// and SGRCoverEditor (Redesigned/Kit/SGRCoverKit.h), ported here so the album area has them without
// another agent's Kit file being touched.
//
//     SGRAlbumFootDate         a label for the date under an album's line
//     SGRCommunityReport       the menu a held cover offers, reporting the cover by id
//     SGRCoverClipView         a looping video cover, drawn by an AVPlayerLayer
//     SGRCoverEditorPlayerView the player view the cover editor crops against
//     SGRCoverHold             the long press that opens a cover's menu, in an area and once held
//     SGRCoverShareLine        one line under a cover: what it is, and Share
//     SGRCoverThumbLook        one thumbnail of the cover sheet: kind, picked source, poster and clip
//
// The one class that cannot live here, SGROwnCoverAdd, is in AlbumOwnCoverAdd.h: Redesigned/Kit's
// SGRCoverKit.h already declares a C function of that name, and a class and a function of one name
// cannot be seen by one translation unit, so the class is kept in a file that never imports the Kit.
//
// Threading: the views and the sheet are main thread only; the models are safe anywhere.
#import <UIKit/UIKit.h>
#import <PhotosUI/PhotosUI.h>
#import "Redesigned/Kit/SGRCoverKit.h"

#pragma mark - SGRAlbumFootDate

// The date at the foot of an album page (Chroma draws it in the album's own grey).
@interface SGRAlbumFootDate : UILabel
@end

#pragma mark - SGRCommunityReport

// What a held cover offers besides picking it: a menu whose one action reports the cover. Spour has no
// cover service to send the report to (Redesigned/Kit/SGRCoverKit.h), so the action keeps the id on the
// pasteboard and logs it -- the same place a service would be dropped in.
@interface SGRCommunityReport : NSObject <UIContextMenuInteractionDelegate>
@property (nonatomic, copy) NSString *coverID;
@end

#pragma mark - SGRCoverClipView

// An animated cover: a file played muted on a loop, filling the view. It plays only while it is in a
// window and the app is in front, and it lets the screen lock: it is a picture, not a video.
@interface SGRCoverClipView : UIView
- (instancetype)initWithFile:(NSURL *)file;
@end

#pragma mark - SGRCoverEditorPlayerView

// The view the cover editor plays its clip in: an AVPlayerLayer and nothing else, so the clip is drawn
// without a view per frame.
@interface SGRCoverEditorPlayerView : UIView
@end

#pragma mark - SGRCoverHold

// A long press on a cover. `inArea` answers whether the press may begin where it is (the cover's own
// square, not the page under it) and `held` runs once it has been held.
@interface SGRCoverHold : NSObject <UIGestureRecognizerDelegate>
@property (nonatomic, copy) BOOL (^inArea)(UIGestureRecognizer *recognizer);
@property (nonatomic, copy) void (^held)(UIGestureRecognizer *recognizer);
- (void)fire:(UIGestureRecognizer *)recognizer;
@end

#pragma mark - SGRCoverShareLine

// The line under a cover's picture: its title and what kind of cover it is, and a Share button that
// shares the title and the Spotify link. It keeps nothing alive but its labels.
@interface SGRCoverShareLine : UIStackView
- (instancetype)initWithItem:(SGRCoverItem *)item kind:(NSString *)kind spotifyID:(NSString *)spotifyID fileID:(NSString *)fileID;
- (void)refresh;
- (void)share;
@end

#pragma mark - SGRCoverThumbLook

// One thumbnail of the cover sheet: what kind of media it is, which source was picked, the still to
// show while the clip loads, and the clip itself. `waiting` while there is nothing to draw yet.
@interface SGRCoverThumbLook : NSObject
@property (nonatomic) NSInteger kind;
@property (nonatomic, copy) NSString *pick;
@property (nonatomic, strong) UIImage *poster;
@property (nonatomic, strong) NSURL *clip;
@property (nonatomic) BOOL waiting;
@end
