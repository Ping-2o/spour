// The disc viewer: the cover as a spinning record, opened from the stage thumbnail and closed by a
// tap or a pull down.
//
//     SGRDiscMetal        the layer the disc's metal look would be drawn on (CAMetalLayer)
//     SGRDiscView         the record: the artwork in a round body, spinning, tilting with the device,
//                         able to slide and tuck
//     SGRDiscTicker       the display link that turns it
//     SGRDiscViewer       the full screen viewer over the window, with pan, pinch and tap
//     SGRDiscViewerTicker its display link
//     SGRDiscOpener       the tap on the stage thumbnail that opens it
//
// The metal layer draws Chroma's Disc shader (Inline/Disc/Disc.metal) over the record when it can;
// when it cannot, nothing renders into it and the record is the artwork itself, round, spinning and
// tilting, with the reason logged. Marked here rather than faked with a different look.
//
// Threading: main thread only.
#import <UIKit/UIKit.h>

// Opens the viewer for `source`, a view whose centre is where the disc grows from.
void SGRDiscOpenFrom(UIView *source);
// The double tap on `source` that opens it, once per view.
void SGRDiscAttachTo(UIView *source);
