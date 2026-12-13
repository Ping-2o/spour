// The local half of the updater: a ZIP reader for an IPA, the patcher engine that runs the web
// patcher's JavaScript in a WKWebView, and the installer that serves the signed IPA over localhost
// to iOS's own itms-services install. None of this reaches the network beyond the loopback socket
// iOS has to fetch the IPA from.
#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>
#import <WebKit/WebKit.h>

#pragma mark - zip

@interface SGZipEntry : NSObject
@property (nonatomic, copy) NSString *name;
@property (nonatomic) uint16_t method;
@property (nonatomic) uint64_t compressedSize;
@property (nonatomic) uint64_t uncompressedSize;
@property (nonatomic) uint64_t localOffset;
@end

extern NSErrorDomain const SGZipErrorDomain;

// Reads a ZIP's central directory and hands back one entry's bytes. The archive is read, never
// written, so a patched IPA is a fresh file beside the source.
@interface SGUpdaterZipReader : NSObject
@property (nonatomic, readonly) NSURL *url;
@property (nonatomic, readonly) NSArray<SGZipEntry *> *entries;
+ (instancetype)readerWithURL:(NSURL *)url error:(NSError **)error;
- (SGZipEntry *)entryNamed:(NSString *)name;
- (NSData *)dataForEntry:(SGZipEntry *)entry error:(NSError **)error;
- (NSData *)dataForFileNamed:(NSString *)name error:(NSError **)error;
@end

#pragma mark - ipa

// A decrypted Spotify IPA the updater was handed: what it says about itself and where it is.
@interface SGSpotifyIPA : NSObject
@property (nonatomic, readonly) NSURL *url;
@property (nonatomic, copy) NSString *bundleIdentifier;
@property (nonatomic, copy) NSString *version;
@property (nonatomic, readonly) uint64_t size;
+ (instancetype)ipaWithURL:(NSURL *)url error:(NSError **)error;
- (BOOL)isSpotify;   // its bundle id starts com.spotify
- (SGUpdaterZipReader *)reader:(NSError **)error;
@end

#pragma mark - patching

// Runs the web patcher's engine (patcher-engine.js / ChromaUpdate-engine.js) over the IPA in a
// WKWebView, with the IPA served to it through the `chroma-engine://local` scheme and progress
// coming back as script messages. The engine script itself is a resource of the build, not of the
// binary, so it is handed in rather than guessed.
@interface SGUpdaterPatchEngine : NSObject <WKURLSchemeHandler, WKScriptMessageHandler, WKNavigationDelegate>
@property (nonatomic, readonly) NSURL *source;
@property (nonatomic, readonly) NSURL *output;
@property (nonatomic, readonly) double progress;   // 0...1
@property (nonatomic, readonly, getter=isStopped) BOOL stopped;
- (instancetype)initWithSource:(NSURL *)source output:(NSURL *)output;
- (void)runWithScript:(NSString *)script
             progress:(void (^)(double progress, NSString *message))progress
           completion:(void (^)(NSURL *output, NSError *error))completion;
- (void)stop;
@end

#pragma mark - local install

// Serves one IPA to iOS over 127.0.0.1 and opens itms-services with a manifest it builds, which is
// how the app installs an update of itself. `token` is the random path the socket answers on, so
// nothing else on the phone can fetch the file.
@interface SGUpdaterLocalInstaller : NSObject
@property (nonatomic, readonly) NSURL *ipa;
@property (nonatomic, readonly) uint64_t size;
@property (nonatomic, copy) NSString *bundleIdentifier;
@property (nonatomic, copy) NSString *name;
@property (nonatomic, copy) NSString *version;
@property (nonatomic, readonly) BOOL started;
@property (nonatomic, readonly) uint64_t served;
@property (nonatomic, copy) void (^onStart)(NSURL *installURL);
@property (nonatomic, copy) void (^onProgress)(double progress);
- (instancetype)initWithIPA:(NSURL *)ipa;
- (BOOL)startWithError:(NSError **)error;   // opens itms-services through onStart
- (void)stop;
@end

#pragma mark - small helpers

// A document picker whose one callback goes to `done`.
@interface SGUpdaterPickerDelegate : NSObject <UIDocumentPickerDelegate>
@property (nonatomic, copy) void (^done)(NSURL *url);
@end

// Holds the script-message handler weakly, so the WKUserContentController does not keep it alive.
@interface SGUpdaterWeakMessages : NSObject <WKScriptMessageHandler>
@property (nonatomic, weak) id<WKScriptMessageHandler> target;
- (instancetype)initWithTarget:(id<WKScriptMessageHandler>)target;
@end

#pragma mark - the model behind the page

// What the update page and the install flow share: the releases, the certificate, the IPA and
// where an install has got to. A change posts SGUpdaterModelChanged.
extern NSString *const SGUpdaterModelChanged;

@interface SGUpdaterModel : NSObject
@property (class, readonly) SGUpdaterModel *shared;
@property (nonatomic, copy) NSArray *releases;
@property (nonatomic, strong) id certificate;      // SGSigningMaterial
@property (nonatomic, strong) SGSpotifyIPA *ipa;
@property (nonatomic, copy) NSString *phase;        // "idle", "checking", "patching", "signing", "installing"
@property (nonatomic, copy) NSString *message;
@property (nonatomic) double progress;              // 0...1, or -1 when there is none
- (void)changed;
@end

// One install's progress, which the installer reports into and the page reads out.
@interface SGUpdaterInstallSession : NSObject
@property (nonatomic, readonly) NSDate *started;
@property (nonatomic, copy) NSString *phase;
@property (nonatomic) double progress;
@property (nonatomic, strong) NSError *error;
@property (nonatomic, readonly, getter=isFinished) BOOL finished;
- (void)finishWithError:(NSError *)error;
@end
