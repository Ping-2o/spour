#import <arpa/inet.h>
#import <netinet/in.h>
#import <sys/socket.h>
#import <unistd.h>
#import <zlib.h>
#import "Core/SGCore.h"
#import "SGIPA.h"

NSErrorDomain const SGZipErrorDomain = @"spotifyglass.zip";
NSString *const SGUpdaterModelChanged = @"spotifyglass.updater.model";

static NSError *zipError(NSString *message) {
    return [NSError errorWithDomain:SGZipErrorDomain code:1 userInfo:@{NSLocalizedDescriptionKey: message}];
}

static uint32_t read32(const uint8_t *bytes) {
    return (uint32_t)bytes[0] | ((uint32_t)bytes[1] << 8) | ((uint32_t)bytes[2] << 16) | ((uint32_t)bytes[3] << 24);
}
static uint16_t read16(const uint8_t *bytes) {
    return (uint16_t)(bytes[0] | (bytes[1] << 8));
}

#pragma mark - zip

@implementation SGZipEntry
@end

@implementation SGUpdaterZipReader {
    NSURL *_url;
    NSFileHandle *_handle;
    NSArray<SGZipEntry *> *_entries;
}

+ (instancetype)readerWithURL:(NSURL *)url error:(NSError **)error {
    NSFileHandle *handle = [NSFileHandle fileHandleForReadingFromURL:url error:error];
    if (!handle) return nil;
    unsigned long long size = [handle seekToEndOfFile];
    unsigned long long tail = MIN(size, 65557ull);
    [handle seekToFileOffset:size - tail];
    NSData *last = [handle readDataOfLength:(NSUInteger)tail];
    const uint8_t *bytes = last.bytes;
    NSInteger eocd = -1;
    for (NSInteger i = (NSInteger)last.length - 22; i >= 0; i--) {
        if (read32(bytes + i) == 0x06054b50) { eocd = i; break; }
    }
    if (eocd < 0) {
        if (error) *error = zipError(@"The file isn't a ZIP archive.");
        return nil;
    }
    uint16_t count = read16(bytes + eocd + 10);
    uint32_t directorySize = read32(bytes + eocd + 12);
    uint32_t directoryOffset = read32(bytes + eocd + 16);
    [handle seekToFileOffset:directoryOffset];
    NSData *directory = [handle readDataOfLength:directorySize];
    const uint8_t *dir = directory.bytes;
    NSUInteger cursor = 0;
    NSMutableArray<SGZipEntry *> *entries = [NSMutableArray array];
    for (uint16_t i = 0; i < count && cursor + 46 <= directory.length; i++) {
        if (read32(dir + cursor) != 0x02014b50) break;
        SGZipEntry *entry = [SGZipEntry new];
        entry.method = read16(dir + cursor + 10);
        entry.compressedSize = read32(dir + cursor + 20);
        entry.uncompressedSize = read32(dir + cursor + 24);
        uint16_t nameLength = read16(dir + cursor + 28);
        uint16_t extraLength = read16(dir + cursor + 30);
        uint16_t commentLength = read16(dir + cursor + 32);
        entry.localOffset = read32(dir + cursor + 42);
        if (cursor + 46 + nameLength > directory.length) break;
        entry.name = [[NSString alloc] initWithBytes:dir + cursor + 46 length:nameLength encoding:NSUTF8StringEncoding];
        if (entry.name) [entries addObject:entry];
        cursor += 46 + nameLength + extraLength + commentLength;
    }
    SGUpdaterZipReader *reader = [SGUpdaterZipReader new];
    reader->_url = url;
    reader->_handle = handle;
    reader->_entries = entries;
    return reader;
}

- (NSURL *)url { return _url; }
- (NSArray<SGZipEntry *> *)entries { return _entries; }

- (SGZipEntry *)entryNamed:(NSString *)name {
    for (SGZipEntry *entry in _entries) if ([entry.name isEqualToString:name]) return entry;
    return nil;
}

- (NSData *)dataForEntry:(SGZipEntry *)entry error:(NSError **)error {
    if (!entry) {
        if (error) *error = zipError(@"The archive is damaged (no entry).");
        return nil;
    }
    @synchronized (_handle) {
        [_handle seekToFileOffset:entry.localOffset];
        NSData *header = [_handle readDataOfLength:30];
        if (header.length < 30 || read32(header.bytes) != 0x04034b50) {
            if (error) *error = zipError(@"The archive is damaged (local header).");
            return nil;
        }
        uint16_t nameLength = read16(header.bytes + 26);
        uint16_t extraLength = read16(header.bytes + 28);
        [_handle seekToFileOffset:entry.localOffset + 30 + nameLength + extraLength];
        NSData *compressed = [_handle readDataOfLength:(NSUInteger)entry.compressedSize];
        if (compressed.length != entry.compressedSize) {
            if (error) *error = zipError(@"The archive is damaged (short read).");
            return nil;
        }
        if (entry.method == 0) return compressed;
        if (entry.method != 8) {
            if (error) *error = zipError([NSString stringWithFormat:@"The archive uses compression method %d.", entry.method]);
            return nil;
        }
        NSMutableData *out = [NSMutableData dataWithLength:(NSUInteger)entry.uncompressedSize];
        z_stream stream = {0};
        if (inflateInit2(&stream, -MAX_WBITS) != Z_OK) {
            if (error) *error = zipError(@"The archive is damaged (inflate).");
            return nil;
        }
        stream.next_in = (Bytef *)compressed.bytes;
        stream.avail_in = (uInt)compressed.length;
        stream.next_out = out.mutableBytes;
        stream.avail_out = (uInt)out.length;
        int status = inflate(&stream, Z_FINISH);
        inflateEnd(&stream);
        if (status != Z_STREAM_END) {
            if (error) *error = zipError(@"The archive is damaged (inflate failed).");
            return nil;
        }
        return out;
    }
}

- (NSData *)dataForFileNamed:(NSString *)name error:(NSError **)error {
    return [self dataForEntry:[self entryNamed:name] error:error];
}

@end

#pragma mark - ipa

@implementation SGSpotifyIPA {
    NSURL *_url;
    uint64_t _size;
}

+ (instancetype)ipaWithURL:(NSURL *)url error:(NSError **)error {
    SGUpdaterZipReader *reader = [SGUpdaterZipReader readerWithURL:url error:error];
    if (!reader) return nil;
    NSData *info = [reader dataForFileNamed:@"Payload/Spotify.app/Info.plist" error:error];
    NSDictionary *plist = info ? [NSPropertyListSerialization propertyListWithData:info options:0 format:NULL error:NULL] : nil;
    if (![plist isKindOfClass:NSDictionary.class]) {
        if (error) *error = zipError(@"That isn't a Spotify IPA. Pick a decrypted .ipa of Spotify.");
        return nil;
    }
    SGSpotifyIPA *ipa = [SGSpotifyIPA new];
    ipa->_url = url;
    ipa->_bundleIdentifier = [plist[@"CFBundleIdentifier"] copy];
    ipa->_version = [plist[@"CFBundleShortVersionString"] copy];
    NSNumber *size = nil;
    [url getResourceValue:&size forKey:NSURLFileSizeKey error:NULL];
    ipa->_size = size.unsignedLongLongValue;
    return ipa;
}

- (NSURL *)url { return _url; }
- (uint64_t)size { return _size; }

- (BOOL)isSpotify {
    return [self.bundleIdentifier hasPrefix:@"com.spotify."];
}

- (SGUpdaterZipReader *)reader:(NSError **)error {
    return [SGUpdaterZipReader readerWithURL:_url error:error];
}

@end

#pragma mark - patching

@implementation SGUpdaterPatchEngine {
    WKWebView *_webView;
    NSString *_script;
    void (^_progressBlock)(double, NSString *);
    void (^_completion)(NSURL *, NSError *);
    NSFileHandle *_sourceHandle;
    uint64_t _sourceSize;
    BOOL _loaded;
    BOOL _stopped;
}

- (instancetype)initWithSource:(NSURL *)source output:(NSURL *)output {
    if (!(self = [super init])) return nil;
    _source = source;
    _output = output;
    _progress = 0;
    NSNumber *size = nil;
    [source getResourceValue:&size forKey:NSURLFileSizeKey error:NULL];
    _sourceSize = size.unsignedLongLongValue;
    _sourceHandle = [NSFileHandle fileHandleForReadingAtPath:source.path];
    return self;
}

- (BOOL)isStopped { return _stopped; }

- (void)runWithScript:(NSString *)script progress:(void (^)(double, NSString *))progress completion:(void (^)(NSURL *, NSError *))completion {
    _script = [script copy];
    _progressBlock = [progress copy];
    _completion = [completion copy];
    dispatch_async(dispatch_get_main_queue(), ^{
        WKWebViewConfiguration *configuration = [WKWebViewConfiguration new];
        [configuration setURLSchemeHandler:self forURLScheme:@"chroma-engine"];
        SGUpdaterWeakMessages *messages = [[SGUpdaterWeakMessages alloc] initWithTarget:self];
        [configuration.userContentController addScriptMessageHandler:messages name:@"engine"];
        self->_webView = [[WKWebView alloc] initWithFrame:CGRectZero configuration:configuration];
        self->_webView.navigationDelegate = self;
        NSString *html = @"<!doctype html><meta charset=utf-8><script src=\"chroma-engine://local/engine.js\"></script>";
        [self->_webView loadHTMLString:html baseURL:[NSURL URLWithString:@"chroma-engine://local/"]];
    });
}

- (void)stop {
    _stopped = YES;
    dispatch_async(dispatch_get_main_queue(), ^{ [self->_webView stopLoading]; });
}

- (void)webView:(WKWebView *)webView startURLSchemeTask:(id<WKURLSchemeTask>)task {
    NSURL *url = task.request.URL;
    if ([url.path isEqualToString:@"/engine.js"]) {
        NSData *data = [_script dataUsingEncoding:NSUTF8StringEncoding] ?: [NSData data];
        [task didReceiveResponse:[[NSURLResponse alloc] initWithURL:url MIMEType:@"text/javascript" expectedContentLength:data.length textEncodingName:@"utf-8"]];
        [task didReceiveData:data];
        [task didFinish];
        return;
    }
    if ([url.path isEqualToString:@"/source.ipa"] && _sourceHandle) {
        [task didReceiveResponse:[[NSURLResponse alloc] initWithURL:url MIMEType:@"application/octet-stream"
                                              expectedContentLength:(NSInteger)_sourceSize textEncodingName:nil]];
        @synchronized (_sourceHandle) {
            [_sourceHandle seekToFileOffset:0];
            while (!_stopped) {
                NSData *chunk = [_sourceHandle readDataOfLength:1 << 16];
                if (!chunk.length) break;
                [task didReceiveData:chunk];
            }
        }
        [task didFinish];
        return;
    }
    [task didReceiveResponse:[[NSURLResponse alloc] initWithURL:url MIMEType:@"text/plain" expectedContentLength:0 textEncodingName:nil]];
    [task didFinish];
}

- (void)webView:(WKWebView *)webView stopURLSchemeTask:(id<WKURLSchemeTask>)task {
    _stopped = YES;
}

- (void)userContentController:(WKUserContentController *)controller didReceiveScriptMessage:(WKScriptMessage *)message {
    NSDictionary *body = [message.body isKindOfClass:NSDictionary.class] ? message.body : nil;
    id progress = body[@"progress"];
    if ([progress isKindOfClass:NSNumber.class]) {
        double value = [progress doubleValue];
        if (value >= 0) value = MIN(1, MAX(0, value));
        _progress = value;
        if (_progressBlock) _progressBlock(value, [body[@"message"] isKindOfClass:NSString.class] ? body[@"message"] : nil);
    }
    if ([body[@"done"] boolValue] || body[@"error"]) {
        NSError *error = body[@"error"] ? zipError([body[@"error"] description]) : nil;
        if (_completion) _completion(error ? nil : _output, error);
        _completion = nil;
    }
}

- (void)webView:(WKWebView *)webView didFinishNavigation:(WKNavigation *)navigation {
    if (_loaded) return;
    _loaded = YES;
    // The engine reads the IPA through the scheme and reports back on the "engine" message.
    NSString *start = @"window.start && window.start({source: 'chroma-engine://local/source.ipa'});";
    [webView evaluateJavaScript:start completionHandler:nil];
}

- (void)webView:(WKWebView *)webView didFailNavigation:(WKNavigation *)navigation withError:(NSError *)error {
    if (_completion) _completion(nil, error);
    _completion = nil;
}

- (void)webView:(WKWebView *)webView didFailProvisionalNavigation:(WKNavigation *)navigation withError:(NSError *)error {
    if (_completion) _completion(nil, error);
    _completion = nil;
}

- (void)webViewWebContentProcessDidTerminate:(WKWebView *)webView {
    if (_completion) _completion(nil, zipError(@"The patcher stopped."));
    _completion = nil;
}

@end

#pragma mark - local install

@implementation SGUpdaterLocalInstaller {
    int _listener;
    uint16_t _port;
    dispatch_queue_t _queue;
    NSString *_token;
    uint64_t _served;
    BOOL _started;
}

- (instancetype)initWithIPA:(NSURL *)ipa {
    if (!(self = [super init])) return nil;
    _ipa = ipa;
    NSNumber *size = nil;
    [ipa getResourceValue:&size forKey:NSURLFileSizeKey error:NULL];
    _size = size.unsignedLongLongValue;
    uint8_t bytes[16];
    arc4random_buf(bytes, sizeof(bytes));
    NSMutableString *token = [NSMutableString string];
    for (int i = 0; i < 16; i++) [token appendFormat:@"%02x", bytes[i]];
    _token = token;
    _listener = -1;
    _queue = dispatch_queue_create("spotifyglass.updater.install", DISPATCH_QUEUE_SERIAL);
    return self;
}

- (BOOL)started { return _started; }
- (uint64_t)served { return _served; }

- (BOOL)startWithError:(NSError **)error {
    if (_started) return YES;
    int listener = socket(AF_INET, SOCK_STREAM, 0);
    if (listener < 0) {
        if (error) *error = zipError(@"Couldn't start the install on this iPhone. Try again.");
        return NO;
    }
    int yes = 1;
    setsockopt(listener, SOL_SOCKET, SO_REUSEADDR, &yes, sizeof(yes));
    struct sockaddr_in address = {0};
    address.sin_family = AF_INET;
    address.sin_addr.s_addr = htonl(INADDR_LOOPBACK);
    address.sin_port = 0;
    if (bind(listener, (struct sockaddr *)&address, sizeof(address)) != 0 || listen(listener, 4) != 0) {
        close(listener);
        if (error) *error = zipError(@"Couldn't start the install on this iPhone. Try again.");
        return NO;
    }
    socklen_t length = sizeof(address);
    getsockname(listener, (struct sockaddr *)&address, &length);
    _port = ntohs(address.sin_port);
    _listener = listener;
    _started = YES;

    NSURL *manifest = [NSURL URLWithString:[NSString stringWithFormat:@"http://127.0.0.1:%u/%@.plist", _port, _token]];
    NSURL *install = [NSURL URLWithString:[NSString stringWithFormat:@"itms-services://?action=download-manifest&url=%@",
        [manifest.absoluteString stringByAddingPercentEncodingWithAllowedCharacters:NSCharacterSet.URLQueryAllowedCharacterSet]]];
    if (self.onStart) dispatch_async(dispatch_get_main_queue(), ^{ self.onStart(install); });

    __weak typeof(self) weakSelf = self;
    dispatch_async(_queue, ^{ [weakSelf acceptLoop]; });
    return YES;
}

- (void)acceptLoop {
    while (_listener >= 0) {
        int client = accept(_listener, NULL, NULL);
        if (client < 0) break;
        [self serveClient:client];
        close(client);
    }
}

- (void)serveClient:(int)client {
    char buffer[4096] = {0};
    ssize_t got = recv(client, buffer, sizeof(buffer) - 1, 0);
    if (got <= 0) return;
    NSString *request = [[NSString alloc] initWithBytes:buffer length:(NSUInteger)got encoding:NSUTF8StringEncoding] ?: @"";
    NSArray<NSString *> *lines = [request componentsSeparatedByString:@"\r\n"];
    NSArray<NSString *> *parts = [lines.firstObject componentsSeparatedByString:@" "];
    if (parts.count < 2) return;
    BOOL head = [parts[0] isEqualToString:@"HEAD"];
    NSString *path = parts[1];

    uint64_t start = 0, end = _size ? _size - 1 : 0;
    BOOL range = NO;
    for (NSString *line in lines) {
        if (![line.lowercaseString hasPrefix:@"range:"]) continue;
        NSRange equals = [line rangeOfString:@"bytes="];
        if (equals.location == NSNotFound) continue;
        NSString *value = [line substringFromIndex:NSMaxRange(equals)];
        NSArray *pair = [value componentsSeparatedByString:@"-"];
        if (pair.count == 2) {
            start = [pair[0] longLongValue];
            end = [pair[1] length] ? [pair[1] longLongValue] : _size - 1;
            range = YES;
        }
    }

    if ([path isEqualToString:[NSString stringWithFormat:@"/%@.plist", _token]]) {
        NSData *manifest = [[self manifestPlist] dataUsingEncoding:NSUTF8StringEncoding];
        NSString *head0 = [NSString stringWithFormat:@"HTTP/1.1 200 OK\r\nContent-Type: text/xml\r\nContent-Length: %lu\r\nConnection: close\r\n\r\n", (unsigned long)manifest.length];
        (void)send(client, head0.UTF8String, head0.length, 0);
        if (!head) (void)send(client, manifest.bytes, manifest.length, 0);
        return;
    }
    if (![path isEqualToString:[NSString stringWithFormat:@"/%@.ipa", _token]] || !_ipa) {
        const char *notFound = "HTTP/1.1 404 Not Found\r\nContent-Length: 0\r\nConnection: close\r\n\r\n";
        (void)send(client, notFound, strlen(notFound), 0);
        return;
    }
    if (range && (start >= _size || end < start)) {
        NSString *reply = [NSString stringWithFormat:@"HTTP/1.1 416 Range Not Satisfiable\r\nContent-Range: bytes */%llu\r\nConnection: close\r\n\r\n", _size];
        (void)send(client, reply.UTF8String, reply.length, 0);
        return;
    }
    uint64_t length = end - start + 1;
    NSString *header = range
        ? [NSString stringWithFormat:@"HTTP/1.1 206 Partial Content\r\nContent-Range: bytes %llu-%llu/%llu\r\nContent-Type: application/octet-stream\r\nContent-Length: %llu\r\nAccept-Ranges: bytes\r\nConnection: close\r\n\r\n", start, end, _size, length]
        : [NSString stringWithFormat:@"HTTP/1.1 200 OK\r\nContent-Type: application/octet-stream\r\nContent-Length: %llu\r\nAccept-Ranges: bytes\r\nConnection: close\r\n\r\n", length];
    (void)send(client, header.UTF8String, header.length, 0);
    if (head) return;

    NSFileHandle *file = [NSFileHandle fileHandleForReadingAtPath:_ipa.path];
    [file seekToFileOffset:start];
    uint64_t sent = 0;
    while (sent < length) {
        @autoreleasepool {
            NSData *chunk = [file readDataOfLength:(NSUInteger)MIN((uint64_t)(1 << 16), length - sent)];
            if (!chunk.length) break;
            (void)send(client, chunk.bytes, chunk.length, 0);
            sent += chunk.length;
            _served = start + sent;
            if (self.onProgress && _size) {
                double progress = (double)_served / (double)_size;
                dispatch_async(dispatch_get_main_queue(), ^{ self.onProgress(progress); });
            }
        }
    }
    [file closeFile];
}

- (NSString *)manifestPlist {
    NSString *ipa = [NSString stringWithFormat:@"http://127.0.0.1:%u/%@.ipa", _port, _token];
    NSString *bundle = self.bundleIdentifier ?: @"com.spotify.client";
    NSString *name = self.name ?: @"Spotify";
    NSString *version = self.version ?: @"1.0";
    return [NSString stringWithFormat:
        @"<?xml version=\"1.0\" encoding=\"UTF-8\"?>\n"
         "<!DOCTYPE plist PUBLIC \"-//Apple//DTD PLIST 1.0//EN\" \"http://www.apple.com/DTDs/PropertyList-1.0.dtd\">\n"
         "<plist version=\"1.0\"><dict><key>items</key><array><dict>\n"
         "<key>assets</key><array><dict><key>kind</key><string>software-package</string>"
         "<key>url</key><string>%@</string></dict></array>\n"
         "<key>metadata</key><dict><key>bundle-identifier</key><string>%@</string>"
         "<key>bundle-version</key><string>%@</string><key>kind</key><string>software</string>"
         "<key>title</key><string>%@</string></dict>\n"
         "</dict></array></dict></plist>", ipa, bundle, version, name];
}

- (void)stop {
    _started = NO;
    if (_listener >= 0) {
        shutdown(_listener, SHUT_RDWR);
        close(_listener);
        _listener = -1;
    }
}

- (void)dealloc {
    [self stop];
}

@end

#pragma mark - small helpers

@implementation SGUpdaterPickerDelegate
- (void)documentPicker:(UIDocumentPickerViewController *)picker didPickDocumentsAtURLs:(NSArray<NSURL *> *)urls {
    if (self.done) self.done(urls.firstObject);
}
- (void)documentPickerWasCancelled:(UIDocumentPickerViewController *)picker {
    if (self.done) self.done(nil);
}
@end

@implementation SGUpdaterWeakMessages
- (instancetype)initWithTarget:(id<WKScriptMessageHandler>)target {
    if (!(self = [super init])) return nil;
    _target = target;
    return self;
}
- (void)userContentController:(WKUserContentController *)controller didReceiveScriptMessage:(WKScriptMessage *)message {
    [self.target userContentController:controller didReceiveScriptMessage:message];
}
@end

#pragma mark - the model behind the page

@implementation SGUpdaterModel
+ (instancetype)shared {
    static SGUpdaterModel *shared;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ shared = [SGUpdaterModel new]; });
    return shared;
}
- (instancetype)init {
    if (!(self = [super init])) return nil;
    _phase = @"idle";
    _progress = -1;
    return self;
}
- (void)changed {
    [NSNotificationCenter.defaultCenter postNotificationName:SGUpdaterModelChanged object:self];
}
- (void)setPhase:(NSString *)phase { _phase = [phase copy]; [self changed]; }
- (void)setMessage:(NSString *)message { _message = [message copy]; [self changed]; }
- (void)setProgress:(double)progress { _progress = progress; [self changed]; }
@end

@implementation SGUpdaterInstallSession
- (instancetype)init {
    if (!(self = [super init])) return nil;
    _started = NSDate.date;
    _phase = @"starting";
    return self;
}
- (BOOL)isFinished { return self.error != nil || [self.phase isEqualToString:@"done"]; }
- (void)finishWithError:(NSError *)error {
    self.error = error;
    self.phase = error ? @"failed" : @"done";
}
@end
