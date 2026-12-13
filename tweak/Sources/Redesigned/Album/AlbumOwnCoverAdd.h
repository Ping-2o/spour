// Album redesign: adding a cover of your own -- a photo or a file, the editor on it, and the media it
// makes.
//
// It is kept apart from CoverParts.h because Redesigned/Kit's SGRCoverKit.h already declares a C
// function named SGROwnCoverAdd (the shorthand that opens this flow), and one translation unit cannot
// see a class and a function of the same name. This file never imports the Kit: the three Kit types it
// uses are forward-declared here and their methods declared in the .m, so the class can exist beside
// the function without either being renamed.
//
// Threading: main thread only; the pickers call back on it.
#import <UIKit/UIKit.h>
#import <PhotosUI/PhotosUI.h>

@class SGCoverMedia, SGOwnCoverSource;

@interface SGROwnCoverAdd : NSObject <PHPickerViewControllerDelegate, UIDocumentPickerDelegate>
@property (nonatomic, copy) NSString *kind;
@property (nonatomic, copy) NSString *spotifyID;
@property (nonatomic, copy) NSString *slot;
// Called on the main thread with what the editor made, or nil if it was closed.
@property (nonatomic, copy) void (^choose)(SGCoverMedia *media);
@property (nonatomic, strong) UIViewController *sheet;
- (void)start;
- (void)choosePhoto;
- (void)chooseFile;
// Takes a UIImage, an NSURL of an image or movie, or the provider a picker answered with.
- (void)keep:(id)thing;
- (void)loadImageFrom:(id)provider;
- (void)received:(id)thing from:(NSString *)where;
// Runs `block` once the sheet is gone, checking up to `tries` times: a picker dismisses itself as the
// editor is presented, and a presentation on a dismissing controller is dropped.
- (void)whenUncovered:(void (^)(void))block tries:(NSUInteger)tries;
- (void)edit:(SGOwnCoverSource *)source;
@end
