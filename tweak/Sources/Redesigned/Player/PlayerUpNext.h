// The redesign's up next page: the queue the way the Music app shows it, opened from the player's
// queue button instead of Spotify's own queue sheet.
//
//     the header       a grabber, "Up Next" and the queue's context
//     the capsule bar  shuffle, repeat, autoplay, sleep and speed, as capsules the player obeys
//     the list         the track playing, then what comes next, then what played, each row with its
//                      artwork, title, artist and length; a swipe on a row offers Play next, a hold
//                      starts selecting, and a tap plays the row
//     the select bar   how many rows are selected, and what to do with them
//     the toast        one line of feedback, fading away by itself
//
// The queue is Spotify's and the mod only reads it (Shared/Player/SGQueue.h): a row plays by
// skipping to its track, and the edits the player's commands do not offer say so.
//
// Threading: main thread only.
#import <UIKit/UIKit.h>

// On by default: the redesign's queue button opens this page.
#define SGRKeyUpNext @"spotifyglass.redesign.player.upNext"
BOOL SGRUpNextEnabled(void);

// Hands the player's queue control over to this page: a tap opens it here instead of Spotify's queue.
// Called again on each layout pass, it keeps one gesture on the control.
void SGRUpNextAttachToQueueControl(UIView *control);

// Opens the page over whatever is on top of the app's screens.
void SGRUpNextPresent(void);
