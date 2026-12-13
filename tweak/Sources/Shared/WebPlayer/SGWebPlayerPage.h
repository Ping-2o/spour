// Web player: the built-in engine page served over chroma-engine://local when no bundle of the
// user's is in Documents/spoti.pw/WebPlayer. It draws the state native sends and answers the same
// messages as the production bundle (WebPlayerJS.h), so the native side can be tried on its own.
#import <Foundation/Foundation.h>

NSString *SGWebPlayerPageHTML(void);
NSString *SGWebPlayerPageJS(void);
NSString *SGWebPlayerPageCSS(void);
