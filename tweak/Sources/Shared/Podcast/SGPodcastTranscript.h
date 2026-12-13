// The podcast transcript's shared pieces: the one notification the transcript, the stage content and
// the player's transcript button pass between each other, under the key Chroma uses.
//
// Posted on the main thread when the episode's transcript lines change, with the lines (an NSArray of
// SGRTranscriptLine) under "lines" and the episode's URI under "episode" when one is known.
#import <Foundation/Foundation.h>

extern NSNotificationName const SGPodcastTranscriptDidChangeNotification;   // spotifyglass.podcastTranscriptDidChange
