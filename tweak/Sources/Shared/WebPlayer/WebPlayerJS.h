// Web player: the contract between the native side and the page. The page is JavaScript in the
// engine bundle; nothing else knows these names, so they are written down once here and in the
// bundle's own documentation.
//
// Native -> page, by evaluating `window.chromaNative.receive(<json>)`:
//
//   {"kind":"state","payload":{                     what to draw
//      "title","artist","line","nextLine","mark",
//      "position","duration","live","controlled","paused","upNext",
//      "past":[line...], "next":[line...], "artwork":"<base64 image>" }}
//   {"kind":"settings","payload":{                 what Mod Settings picked
//      "layout":0|1|2, "lyricsSize":0|1|2, "upNext":bool, "background":0|1,
//      "shader":"<id>", "access":0|1|2, "control":0|1|2, "shuffle":bool}}
//   {"kind":"library","payload":{                  what the page may browse
//      "refs":[ref...], "collections":[ref...], "automatic":[ref...],
//      "favourites":[ref...], "names":{ref:name}}}
//   {"kind":"command","name":"play|pause|next|previous|seek|shuffle|repeat","value":any}
//   {"kind":"close"}
//
// Page -> native, by `window.webkit.messageHandlers.chroma.postMessage(<json>)`, the same envelopes:
//
//   {"kind":"ready"}                               the page is up; native answers with state,
//                                                  settings and library
//   {"kind":"state","payload":{...}}               the page's own view of what it plays; it wins
//                                                  over Spotify's state until the page closes
//   {"kind":"command","name":"...","value":...}    a control the browser asked for; applied only
//                                                  while access is not nobody and control is
//                                                  not nobody
//   {"kind":"library","payload":{...}}             the page's library, kept in SGWebLibrary
//   {"kind":"link","id":"..."}                     the page wants a link for this id
//   {"kind":"stream","url":"..."}                  the page wants the live stream opened
//   {"kind":"close"}                               the page is going away
//
// Over the network (the live stream), each event is
// `{"kind":"...","blob":"<sealed>"}` where blob is SGWebPlayerCrypto.seal of the envelope's JSON
// under the session secret, with the kind as the associated data. The page opens it with
// SGWebPlayerCrypto.open and the native side opens what it sends back.
#import <Foundation/Foundation.h>

extern NSString *const SGWebMessageHandlerName;   // "chroma"
extern NSString *const SGWebScheme;                // "chroma-engine"
