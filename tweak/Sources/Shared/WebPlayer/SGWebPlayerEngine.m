// Web player: the native half of the page (SGWebPlayerEngine.h, WebPlayer.h, WebPlayerJS.h).
#import "SGWebPlayerEngine.h"
#import "SGWebPlayerState.h"
#import "SGWebPlayerWatch.h"
#import "SGWebLibrary.h"
#import "SGWebLinkStreamDelegate.h"
#import "SGEsperantoStreamState.h"
#import "SGWebPlayerPage.h"
#import "WebPlayerJS.h"
#import "Core/SGCore.h"
#import <Security/Security.h>

NSString *const SGWebMessageHandlerName = @"chroma";
NSString *const SGWebScheme = @"chroma-engine";
NSNotificationName const SGWebPlayerDidChangeNotification = @"pw.chroma.webplayer";
NSNotificationName const SGWebPlayerBeatNotification = @"pw.chroma.webplayer.beat";

// The link is kept here; it is the one key this port adds to the set the report recovered, because
// the link has to live somewhere and the binary's string list shows every other key.
static NSString *const SGKeyWebPlayerLink = @"spotifyglass.webPlayer.link";
static NSString *const kWebHost = @"chroma.pw";
static NSString *const kStreamURL = @"https://chroma.pw/api/app/live/stream";
static NSString *const kKeychainService = @"pw.spoti.spotifyglass.webplayer";
static NSString *const kKeychainAccount = @"live-secret";

#pragma mark - Stored settings

static NSInteger webChoice(NSString *key, NSInteger count) {
    NSInteger value = SGInt(key, 0);
    return MAX(0, MIN(count - 1, value));
}

SGWebAccess SGWebPlayerAccess(void) { return (SGWebAccess)webChoice(SGKeyWebPlayerAccess, 3); }
SGWebAccess SGWebPlayerControl(void) { return (SGWebAccess)webChoice(SGKeyWebPlayerControl, 3); }
SGWebLayout SGWebPlayerLayout(void) { return (SGWebLayout)webChoice(SGKeyWebPlayerLayout, 3); }
SGWebLyricsSize SGWebPlayerLyricsSize(void) { return (SGWebLyricsSize)webChoice(SGKeyWebPlayerLyricsSize, 3); }
SGWebBackground SGWebPlayerBackground(void) { return (SGWebBackground)webChoice(SGKeyWebPlayerBackground, 2); }

NSString *SGWebPlayerHost(void) {
    NSURL *url = [NSURL URLWithString:SGWebPlayerLink()];
    return url.host.length ? url.host : kWebHost;
}

NSString *SGWebPlayerLink(void) {
    NSString *link = [NSUserDefaults.standardUserDefaults stringForKey:SGKeyWebPlayerLink];
    return link.length ? link : SGWebPlayerNewLink();
}

void SGWebPlayerSetLink(NSString *link) {
    if (![link isKindOfClass:NSString.class]) return;
    [NSUserDefaults.standardUserDefaults setObject:link forKey:SGKeyWebPlayerLink];
    SGWebPlayerPostChange();
}

NSString *SGWebPlayerNewLink(void) {
    NSData *bytes = [SGWebPlayerCrypto randomSecret];
    NSString *identifier = bytes ? [SGWebPlayerCrypto base64URL:bytes] : NSUUID.UUID.UUIDString;
    identifier = [identifier stringByReplacingOccurrencesOfString:@"-" withString:@""];
    identifier = identifier.length > 14 ? [identifier substringToIndex:14] : identifier;
    NSString *link = [NSString stringWithFormat:@"https://%@/live#%@", kWebHost, identifier.lowercaseString];
    SGWebPlayerSetLink(link);
    return link;
}

#pragma mark - Keychain

NSData *SGWebPlayerSecret(void) {
    NSDictionary *query = @{
        (__bridge id)kSecClass: (__bridge id)kSecClassGenericPassword,
        (__bridge id)kSecAttrService: kKeychainService,
        (__bridge id)kSecAttrAccount: kKeychainAccount,
        (__bridge id)kSecReturnData: @YES,
        (__bridge id)kSecMatchLimit: (__bridge id)kSecMatchLimitOne,
    };
    CFTypeRef result = NULL;
    if (SecItemCopyMatching((__bridge CFDictionaryRef)query, &result) == errSecSuccess && result) {
        return CFBridgingRelease(result);
    }
    NSData *secret = [SGWebPlayerCrypto randomSecret];
    if (!secret) return nil;
    NSDictionary *item = @{
        (__bridge id)kSecClass: (__bridge id)kSecClassGenericPassword,
        (__bridge id)kSecAttrService: kKeychainService,
        (__bridge id)kSecAttrAccount: kKeychainAccount,
        (__bridge id)kSecValueData: secret,
        (__bridge id)kSecAttrAccessible: (__bridge id)kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly,
    };
    SecItemDelete((__bridge CFDictionaryRef)query);
    if (SecItemAdd((__bridge CFDictionaryRef)item, NULL) != errSecSuccess) return nil;
    return secret;
}

void SGWebPlayerForgetSecret(void) {
    NSDictionary *query = @{
        (__bridge id)kSecClass: (__bridge id)kSecClassGenericPassword,
        (__bridge id)kSecAttrService: kKeychainService,
        (__bridge id)kSecAttrAccount: kKeychainAccount,
    };
    SecItemDelete((__bridge CFDictionaryRef)query);
}

NSString *SGWebPlayerLiveIdentifier(void) {
    NSData *secret = SGWebPlayerSecret();
    return secret ? [SGWebPlayerCrypto liveIdentifier:secret] : nil;
}

#pragma mark - The scheme handler

// Serves the engine bundle: the files in Documents/spoti.pw/WebPlayer when there are any, the small
// built-in page otherwise. A task can be stopped between two deliveries, and delivering after that
// is an exception, so the stopped ones are remembered.
@interface SGWebSchemeHandler : NSObject <WKURLSchemeHandler>
@end

@implementation SGWebSchemeHandler {
    NSHashTable<id<WKURLSchemeTask>> *_stopped;
}

- (instancetype)init {
    if (!(self = [super init])) return nil;
    // Weak and by object identity: an entry goes when its task does, so the set cannot grow forever
    // and a new task at an old address is not mistaken for a stopped one.
    _stopped = [NSHashTable weakObjectsHashTable];
    return self;
}

static NSString *SGWebBundleDirectory(void) {
    NSString *documents = NSSearchPathForDirectoriesInDomains(NSDocumentDirectory, NSUserDomainMask, YES).firstObject;
    return [documents stringByAppendingPathComponent:@"spoti.pw/WebPlayer"];
}

static NSString *SGWebMIME(NSString *path) {
    NSString *extension = path.pathExtension.lowercaseString;
    if ([extension isEqualToString:@"js"]) return @"text/javascript";
    if ([extension isEqualToString:@"css"]) return @"text/css";
    if ([extension isEqualToString:@"json"]) return @"application/json";
    if ([extension isEqualToString:@"svg"]) return @"image/svg+xml";
    if ([extension isEqualToString:@"png"]) return @"image/png";
    if ([extension isEqualToString:@"jpg"] || [extension isEqualToString:@"jpeg"]) return @"image/jpeg";
    if ([extension isEqualToString:@"webp"]) return @"image/webp";
    if ([extension isEqualToString:@"woff2"]) return @"font/woff2";
    return @"text/html";
}

- (NSData *)dataForPath:(NSString *)path {
    if ([path isEqualToString:@"/"] || [path isEqualToString:@"/index.html"]) return [SGWebPlayerPageHTML() dataUsingEncoding:NSUTF8StringEncoding];
    if ([path isEqualToString:@"/engine.js"]) return [SGWebPlayerPageJS() dataUsingEncoding:NSUTF8StringEncoding];
    if ([path isEqualToString:@"/player.css"]) return [SGWebPlayerPageCSS() dataUsingEncoding:NSUTF8StringEncoding];
    // A file the user put in the bundle, never above its directory.
    NSString *relative = path.stringByRemovingPercentEncoding;
    if ([relative hasPrefix:@"/"]) relative = [relative substringFromIndex:1];
    if (!relative.length || [relative containsString:@".."]) return nil;
    NSString *file = [SGWebBundleDirectory() stringByAppendingPathComponent:relative];
    return [NSData dataWithContentsOfFile:file];
}

- (void)webView:(WKWebView *)webView startURLSchemeTask:(id<WKURLSchemeTask>)urlSchemeTask {
    NSURL *url = urlSchemeTask.request.URL;
    NSString *path = url.path.length ? url.path : @"/";
    NSData *data = [self dataForPath:path];
    if (!data) {
        [urlSchemeTask didFailWithError:[NSError errorWithDomain:@"chroma-engine" code:404
            userInfo:@{NSLocalizedDescriptionKey: [NSString stringWithFormat:@"no %@", path]}]];
        return;
    }
    if ([_stopped containsObject:urlSchemeTask]) return;
    NSHTTPURLResponse *response = [[NSHTTPURLResponse alloc] initWithURL:url statusCode:200 HTTPVersion:@"HTTP/1.1"
        headerFields:@{@"Content-Type": SGWebMIME(path), @"Cache-Control": @"no-store"}];
    [urlSchemeTask didReceiveResponse:response];
    if ([_stopped containsObject:urlSchemeTask]) return;
    [urlSchemeTask didReceiveData:data];
    if ([_stopped containsObject:urlSchemeTask]) return;
    [urlSchemeTask didFinish];
}

- (void)webView:(WKWebView *)webView stopURLSchemeTask:(id<WKURLSchemeTask>)urlSchemeTask {
    [_stopped addObject:urlSchemeTask];
}

@end

#pragma mark - The message bridge

// The proxy is built before the engine's own implementation, so the message it forwards is declared here.
@interface SGWebPlayerEngine (SGWebMessages)
- (void)receive:(id)message;
@end

@interface SGWebMessageProxy : NSObject <WKScriptMessageHandler>
@property (nonatomic, weak) SGWebPlayerEngine *engine;
@end

@implementation SGWebMessageProxy
- (void)userContentController:(WKUserContentController *)controller didReceiveScriptMessage:(WKScriptMessage *)message {
    if (![message.name isEqualToString:SGWebMessageHandlerName]) return;
    [self.engine receive:message.body];
}
@end

#pragma mark - The engine

@interface SGWebPlayerEngine () <WKNavigationDelegate>
@end

static SGWebPlayerEngine *sgEngine;

@implementation SGWebPlayerEngine {
    WKWebView *_webView;
    SGWebSchemeHandler *_scheme;
    SGWebMessageProxy *_proxy;
    SGWebLibrary *_library;
    NSString *_link;
    BOOL _running;
    BOOL _loaded;
    NSMutableArray<NSDictionary *> *_waiting;
    NSURLSession *_streamSession;
    NSURLSessionDataTask *_streamTask;
    SGEsperantoStreamState *_streamState;
    SGWebLinkStreamDelegate *_streamDelegate;
}

+ (instancetype)shared {
    static dispatch_once_t once;
    dispatch_once(&once, ^{ sgEngine = [SGWebPlayerEngine new]; });
    return sgEngine;
}

- (instancetype)init {
    if (!(self = [super init])) return nil;
    _library = [SGWebLibrary libraryWithMost:64];
    _waiting = [NSMutableArray array];
    return self;
}

- (BOOL)running { return _running; }
- (SGWebLibrary *)library { return _library; }
- (void)setLibrary:(SGWebLibrary *)library { _library = library ?: [SGWebLibrary libraryWithMost:64]; }
- (NSString *)link { return _link ?: SGWebPlayerLink(); }
- (void)setLink:(NSString *)link { _link = link; SGWebPlayerSetLink(link); }
- (WKWebView *)webView {
    [self buildWebViewIfNeeded];
    return _webView;
}

- (WKWebViewConfiguration *)configuration {
    WKWebViewConfiguration *configuration = [WKWebViewConfiguration new];
    if (!_scheme) _scheme = [SGWebSchemeHandler new];
    [configuration setURLSchemeHandler:_scheme forURLScheme:SGWebScheme];
    WKUserContentController *controller = [WKUserContentController new];
    _proxy = [SGWebMessageProxy new];
    _proxy.engine = self;
    [controller addScriptMessageHandler:_proxy name:SGWebMessageHandlerName];
    // The bridge the page calls back through, and the object native calls into.
    NSString *bridge = @"window.chromaNative = window.chromaNative || {};"
        "window.chromaNative.receive = function (envelope) {"
        "  try { (window.chromaPage && window.chromaPage.receive)(envelope); } catch (e) {}"
        "};";
    [controller addUserScript:[[WKUserScript alloc] initWithSource:bridge
        injectionTime:WKUserScriptInjectionTimeAtDocumentStart forMainFrameOnly:YES]];
    configuration.userContentController = controller;
    configuration.allowsInlineMediaPlayback = YES;
    configuration.mediaTypesRequiringUserActionForPlayback = WKAudiovisualMediaTypeNone;
    return configuration;
}

- (void)buildWebViewIfNeeded {
    if (_webView) return;
    if (!NSThread.isMainThread) {
        dispatch_async(dispatch_get_main_queue(), ^{ [self buildWebViewIfNeeded]; });
        return;
    }
    _webView = [[WKWebView alloc] initWithFrame:CGRectZero configuration:[self configuration]];
    _webView.navigationDelegate = self;
    _webView.opaque = NO;
    _webView.backgroundColor = UIColor.clearColor;
    _webView.scrollView.backgroundColor = UIColor.clearColor;
    _webView.scrollView.bounces = YES;
    NSURL *url = [NSURL URLWithString:[NSString stringWithFormat:@"%@://local/index.html", SGWebScheme]];
    [_webView loadRequest:[NSURLRequest requestWithURL:url]];
    SGLog(@"web player: page %@", url);
}

- (void)start {
    if (!NSThread.isMainThread) {
        dispatch_async(dispatch_get_main_queue(), ^{ [self start]; });
        return;
    }
    if (_running || !SGFlag(SGKeyWebPlayer, NO)) return;
    _running = YES;
    _link = SGWebPlayerLink();
    [self buildWebViewIfNeeded];
    [SGWebPlayerWatch init];
    [self sendSettings];
    [self sendState];
    [self sendLibrary];
    [self openStream];
    SGWebPlayerPostChange();
}

- (void)stop {
    if (!NSThread.isMainThread) {
        dispatch_async(dispatch_get_main_queue(), ^{ [self stop]; });
        return;
    }
    if (!_running) return;
    _running = NO;
    [self sendEnvelope:@{@"kind": @"close"}];
    [self closeStream];
    [_webView stopLoading];
    SGWebPlayerPostChange();
}

#pragma mark Messages out

- (void)sendEnvelope:(NSDictionary *)envelope {
    if (!_loaded) {
        if (envelope) [_waiting addObject:envelope];
        return;
    }
    NSData *data = [NSJSONSerialization isValidJSONObject:envelope]
        ? [NSJSONSerialization dataWithJSONObject:envelope options:0 error:NULL] : nil;
    if (!data) return;
    NSString *json = [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding];
    NSString *script = [NSString stringWithFormat:@"window.chromaNative && window.chromaNative.receive(%@);", json];
    [_webView evaluateJavaScript:script completionHandler:nil];
}

- (void)sendState {
    SGWebPlayerSnapshot *snapshot = SGWebPlayerState();
    snapshot.layout = SGWebPlayerLayout();
    snapshot.lyricsSize = SGWebPlayerLyricsSize();
    [self sendEnvelope:@{@"kind": @"state", @"payload": [snapshot values]}];
}

- (void)sendSettings {
    [self sendEnvelope:@{@"kind": @"settings", @"payload": @{
        @"layout": @(SGWebPlayerLayout()),
        @"lyricsSize": @(SGWebPlayerLyricsSize()),
        @"upNext": @(SGEnabled(SGKeyWebPlayerUpNext)),
        @"background": @(SGWebPlayerBackground()),
        @"shader": [NSUserDefaults.standardUserDefaults stringForKey:SGKeyWebPlayerShader] ?: @"",
        @"access": @(SGWebPlayerAccess()),
        @"control": @(SGWebPlayerControl()),
        @"shuffle": @(SGEnabled(SGKeyWebPlayerShuffle)),
    }}];
}

- (void)sendLibrary {
    [self sendEnvelope:@{@"kind": @"library", @"payload": [_library values]}];
}

- (void)sendCommand:(NSString *)name value:(id)value {
    if (!name.length) return;
    NSMutableDictionary *envelope = [@{@"kind": @"command", @"name": name} mutableCopy];
    if (value) envelope[@"value"] = value;
    [self sendEnvelope:envelope];
}

#pragma mark Messages in

- (void)receive:(id)message {
    if (![message isKindOfClass:NSDictionary.class]) return;
    if (!NSThread.isMainThread) {
        dispatch_async(dispatch_get_main_queue(), ^{ [self receive:message]; });
        return;
    }
    NSDictionary *envelope = message;
    NSString *kind = envelope[@"kind"];
    if (![kind isKindOfClass:NSString.class]) return;
    if ([kind isEqualToString:@"ready"]) {
        _loaded = YES;
        [self sendEnvelope:@{@"kind": @"link", @"link": self.link}];
        [self sendSettings];
        [self sendState];
        [self sendLibrary];
        NSArray *waiting = _waiting.copy;
        [_waiting removeAllObjects];
        for (NSDictionary *pending in waiting) [self sendEnvelope:pending];
    } else if ([kind isEqualToString:@"state"]) {
        SGWebPlayerSnapshot *snapshot = [SGWebPlayerState() copy];
        [snapshot take:envelope[@"payload"]];
        SGWebPlayerSetState(snapshot);
        SGWebPlayerPostChange();
    } else if ([kind isEqualToString:@"command"]) {
        if (SGWebPlayerAccess() == SGWebAccessNobody || SGWebPlayerControl() == SGWebAccessNobody) return;
        [[SGWebPlayerWatch init] playerDidReport:envelope];
    } else if ([kind isEqualToString:@"library"]) {
        [_library take:envelope[@"payload"]];
    } else if ([kind isEqualToString:@"link"]) {
        NSString *identifier = envelope[@"id"];
        if ([identifier isKindOfClass:NSString.class]) {
            [self sendEnvelope:@{@"kind": @"link", @"link": [NSString stringWithFormat:@"https://%@/live#%@", kWebHost, identifier]}];
        }
    } else if ([kind isEqualToString:@"stream"]) {
        [self openStream];
    } else if ([kind isEqualToString:@"close"]) {
        [self stop];
    }
}

- (void)webView:(WKWebView *)webView didFailNavigation:(WKNavigation *)navigation withError:(NSError *)error {
    SGLog(@"web player: navigation failed: %@", error.localizedDescription);
}

#pragma mark The live stream

- (void)openStream {
    if (_streamTask || !_running) return;
    NSData *secret = SGWebPlayerSecret();
    if (!secret) return;
    NSDictionary *hello = @{@"id": SGWebPlayerLink() ?: @"", @"access": @(SGWebPlayerAccess()),
                            @"control": @(SGWebPlayerControl())};
    NSData *helloData = [NSJSONSerialization dataWithJSONObject:hello options:0 error:NULL];
    NSString *sealed = helloData ? [SGWebPlayerCrypto sealData:helloData secret:secret kind:@"live"] : nil;
    NSMutableURLRequest *request = [NSMutableURLRequest requestWithURL:[NSURL URLWithString:kStreamURL]];
    request.timeoutInterval = 60 * 60;
    [request setValue:@"text/event-stream" forHTTPHeaderField:@"Accept"];
    if (sealed) [request setValue:sealed forHTTPHeaderField:@"X-Chroma-Live"];

    _streamState = [SGEsperantoStreamState new];
    _streamDelegate = [[SGWebLinkStreamDelegate alloc] initWithState:_streamState];
    __weak SGWebPlayerEngine *weakSelf = self;
    __weak SGEsperantoStreamState *weakState = _streamState;
    NSData *streamSecret = secret;
    _streamDelegate.onEvent = ^(NSDictionary *event) {
        if (weakState.isOver) return;
        NSString *blob = event[@"blob"];
        NSString *eventKind = [event[@"kind"] isKindOfClass:NSString.class] ? event[@"kind"] : @"live";
        NSDictionary *opened = event;
        if ([blob isKindOfClass:NSString.class]) {
            NSData *data = [SGWebPlayerCrypto openBlob:blob secret:streamSecret kind:eventKind];
            id decoded = data ? [NSJSONSerialization JSONObjectWithData:data options:0 error:NULL] : nil;
            if ([decoded isKindOfClass:NSDictionary.class]) opened = decoded;
        }
        [weakSelf receive:opened];
    };
    _streamDelegate.onEnd = ^(NSError *error) {
        if (error) SGLog(@"web player: stream ended: %@", error.localizedDescription);
        SGWebPlayerEngine *engine = weakSelf;
        if (!engine) return;
        dispatch_async(dispatch_get_main_queue(), ^{ [engine setStreamTask:nil]; });
    };
    _streamSession = [NSURLSession sessionWithConfiguration:NSURLSessionConfiguration.defaultSessionConfiguration
        delegate:_streamDelegate delegateQueue:nil];
    _streamTask = [_streamSession dataTaskWithRequest:request];
    _streamState.lifetime = _streamTask;
    [_streamTask resume];
}

- (void)setStreamTask:(NSURLSessionDataTask *)task { _streamTask = task; }

- (void)closeStream {
    [_streamTask cancel];
    _streamTask = nil;
    [_streamSession invalidateAndCancel];
    _streamSession = nil;
    _streamDelegate = nil;
    [_streamState finish];
    _streamState = nil;
}

@end

#pragma mark - Entry points

BOOL SGWebPlayerRunning(void) { return SGWebPlayerEngine.shared.running; }
void SGWebPlayerStart(void) { [SGWebPlayerEngine.shared start]; }
void SGWebPlayerStop(void) { [SGWebPlayerEngine.shared stop]; }
WKWebView *SGWebPlayerWebView(void) { return SGWebPlayerEngine.shared.webView; }
void SGWebPlayerSendState(void) { [SGWebPlayerEngine.shared sendState]; }
