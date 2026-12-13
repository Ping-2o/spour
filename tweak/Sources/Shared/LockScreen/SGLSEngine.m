// See SGLSEngine.h.
#import <JavaScriptCore/JavaScriptCore.h>
#import "Core/SGCore.h"
#import "SGLSFonts.h"
#import "SGLSEngine.h"
#import "SGLockStyle.h"
#import "SGLSPainter.h"

// The limits the Workshop's engine applies: styles are text, and a runaway sheet would hang the
// lock screen. CSS 64 KB, template 8 KB.
static const NSUInteger kMaxCSS = 64 * 1024;
static const NSUInteger kMaxTemplate = 8 * 1024;

// The fallback engine: a small CSS + template renderer that produces the same display list the
// Workshop's engine.js does. It knows colours, linear and radial backgrounds, font size and weight,
// alignment, opacity and the card's padding; a downloaded engine.js replaces it for everything more.
static NSString *const kFallbackEngine = @"(function(){\n"
"  var VERSION = 1, APP_BUILTINS = ['builtin:classic','builtin:vinyl','builtin:messages'];\n"
"  function sampleCard(kind){\n"
"    var base = { kind: kind || 'line', line: 'We ran before the doors could close', prev: 'The platform lights were humming low', next: 'And laughed the whole way through the tunnel', translation: '', time: '1:42', prevTime: '1:38', nextTime: '1:47', index: 12, count: 38, progress: 0.38, title: 'Last Train Home', artist: 'The Demo Band', album: 'Night Lines', lang: 'en', dir: 'ltr', now: { clock: '9:41 AM', hour: '9', minute: '41', period: 'AM', date: 'Thursday, October 15', weekday: 'Thursday', day: '15', month: 'October', year: '2026', hours: 9, minutes: 41 }, palette: { accent: '#f29a5a', c1: '#f29a5a', c2: '#c8566a', c3: '#0c1433', c4: '#ffe2a8' } };\n"
"    if (kind === 'intro') { base.line = '\\u266A'; base.prev = ''; base.translation = ''; base.time = '0:00'; base.index = 0; base.progress = 0; }\n"
"    if (kind === 'gap') { base.line = '\\u266A'; base.translation = ''; base.time = '2:31'; base.progress = 0.62; }\n"
"    if (kind === 'outro') { base.line = '\\u266A'; base.next = ''; base.translation = ''; base.time = '3:58'; base.index = 38; base.progress = 1; }\n"
"    return base;\n"
"  }\n"
"  function rules(css){\n"
"    var out = {};\n"
"    (css || '').split('}').forEach(function(block){\n"
"      var i = block.indexOf('{'); if (i < 0) return;\n"
"      var decls = {};\n"
"      block.slice(i + 1).split(';').forEach(function(d){ var j = d.indexOf(':'); if (j < 0) return; decls[d.slice(0, j).trim().toLowerCase()] = d.slice(j + 1).trim(); });\n"
"      block.slice(0, i).split(',').forEach(function(sel){ out[sel.trim()] = decls; });\n"
"    });\n"
"    return out;\n"
"  }\n"
"  function color(v, palette){\n"
"    if (!v) return [255, 255, 255, 1];\n"
"    v = String(v).trim();\n"
"    if (v === 'transparent') return [0, 0, 0, 0];\n"
"    if (v === 'accent') v = palette.accent || '#ffffff';\n"
"    else if (/^c[1-4]$/.test(v)) v = palette[v] || '#ffffff';\n"
"    var named = { white: '#ffffff', black: '#000000', gray: '#8e8e93', grey: '#8e8e93' };\n"
"    if (named[v]) v = named[v];\n"
"    if (v.charAt(0) === '#') { var h = v.slice(1); if (h.length === 3) h = h.replace(/./g, function(c){ return c + c; }); if (h.length === 6) h += 'ff'; return [parseInt(h.slice(0, 2), 16), parseInt(h.slice(2, 4), 16), parseInt(h.slice(4, 6), 16), parseInt(h.slice(6, 8), 16) / 255]; }\n"
"    if (v.indexOf('rgb') === 0) { var n = v.replace(/[^0-9.,]/g, '').split(',').map(Number); return [n[0], n[1], n[2], n.length > 3 ? n[3] : 1]; }\n"
"    return [255, 255, 255, 1];\n"
"  }\n"
"  function background(v, palette){\n"
"    if (!v) return { kind: 'color', color: [0, 0, 0, 0] };\n"
"    var m = /linear-gradient\\(([^)]*)\\)/.exec(v);\n"
"    if (m) {\n"
"      var parts = m[1].split(','), angle = 180;\n"
"      if (/deg/.test(parts[0])) angle = parseFloat(parts.shift());\n"
"      var stops = parts.map(function(p, i){ p = p.trim().split(/\\s+/); var at = p.length > 1 ? parseFloat(p[p.length - 1]) / 100 : i / (parts.length - 1); return { at: at, color: color(p[0], palette) }; });\n"
"      return { kind: 'linear', angle: angle, stops: stops };\n"
"    }\n"
"    var r = /radial-gradient\\(([^)]*)\\)/.exec(v);\n"
"    if (r) { var ps = r[1].split(','); return { kind: 'radial', stops: ps.map(function(p, i){ p = p.trim().split(/\\s+/); return { at: i / (ps.length - 1), color: color(p[0], palette) }; }) }; }\n"
"    return { kind: 'color', color: color(v, palette) };\n"
"  }\n"
"  function value(data, key){\n"
"    var out = data; key.split('.').forEach(function(part){ out = out == null ? undefined : out[part]; });\n"
"    return out == null ? '' : String(out);\n"
"  }\n"
"  function slots(template, data){\n"
"    var out = [], stack = [], re = /<(\\/?)([a-zA-Z][\\w-]*)([^>]*)>|([^<]+)/g, m;\n"
"    while ((m = re.exec(template))) {\n"
"      if (m[4] != null) { var text = m[4].replace(/\\{\\{\\s*([\\w.]+)\\s*\\}\\}/g, function(_, k){ return value(data, k); }); if (text.trim()) out.push({ tag: stack[stack.length - 1] || 'card', text: text }); }\n"
"      else if (m[1] === '/') stack.pop();\n"
"      else if (!/\\/$/.test(m[3])) stack.push(m[2].toLowerCase());\n"
"    }\n"
"    return out;\n"
"  }\n"
"  function render(input, host){\n"
"    var data = input.data || {}, palette = data.palette || {}, W = input.width || 300, H = input.height || 600;\n"
"    var r = rules(input.css), list = [], problems = [], card = r['card'] || {};\n"
"    list.push({ kind: 'layers', layers: [background(card.background, palette)] });\n"
"    var pad = parseFloat(card.padding) || 16;\n"
"    var entries = slots(input.template || '', data).map(function(it){\n"
"      var s = r[it.tag] || {}, size = parseFloat(s['font-size']) || 16, weight = parseFloat(s['font-weight']) || 400;\n"
"      return { text: it.text, style: s, size: size, font: { family: (s['font-family'] || 'system').replace(/['\"]/g, ''), size: size, weight: weight } };\n"
"    });\n"
"    var gap = 4, total = 0;\n"
"    entries.forEach(function(e){ total += e.size * 1.25 + gap; });\n"
"    var y = Math.max(pad, (H - total) / 2);\n"
"    entries.forEach(function(e){\n"
"      var w = host.measure(e.text, e.font), x = pad;\n"
"      if ((e.style['text-align'] || card['text-align']) === 'center') x = (W - w) / 2;\n"
"      var c = color(e.style.color, palette), opacity = parseFloat(e.style.opacity);\n"
"      if (isNaN(opacity)) opacity = 1;\n"
"      c[3] *= opacity;\n"
"      list.push({ kind: 'text', text: e.text, x: x, y: y + e.size, w: w, font: e.font, color: c });\n"
"      y += e.size * 1.25 + gap;\n"
"    });\n"
"    return { list: list, diagnostics: problems };\n"
"  }\n"
"  var host = {\n"
"    measure: function(text, font){ return __measure(text, font); },\n"
"    metrics: function(font){ var m = __metrics(font); return { ascent: m[0], descent: m[1] }; }\n"
"  };\n"
"  globalThis.ChromaLockStyle = {\n"
"    version: VERSION,\n"
"    builtins: APP_BUILTINS,\n"
"    sample: function(kind){ return sampleCard(kind); },\n"
"    render: function(css, template, data, width, height){\n"
"      var out = render({ css: css, template: template, data: data, width: width, height: height }, host);\n"
"      return JSON.stringify({ list: out.list, problems: out.diagnostics.map(function(d){ return d.message; }) });\n"
"    },\n"
"    check: function(css, template){\n"
"      var problems = [];\n"
"      if ((css || '').length > 65536) problems.push('the stylesheet is over 64 KB');\n"
"      if ((template || '').length > 8192) problems.push('the template is over 8 KB');\n"
"      return JSON.stringify({ problems: problems });\n"
"    }\n"
"  };\n"
"})();\n";

@implementation SGLSEngine {
    JSContext *_context;
    JSValue *_api;
    SGLSFonts *_fonts;
    NSString *_source;
    NSString *_exception;
    NSInteger _version;
    NSArray<NSString *> *_builtins;
}

- (instancetype)initWithSource:(NSString *)source fonts:(SGLSFonts *)fonts {
    if ((self = [super init])) {
        _fonts = fonts ?: [[SGLSFonts alloc] initWithResolver:nil];
        _source = source.length ? source : kFallbackEngine;
        _builtins = @[];
        [self start];
    }
    return self;
}

- (void)start {
    _context = [[JSContext alloc] init];
    __weak SGLSEngine *weakSelf = self;
    _context.exceptionHandler = ^(JSContext *context, JSValue *exception) {
        SGLSEngine *strongSelf = weakSelf;
        if (strongSelf) strongSelf->_exception = [exception toString];
    };
    _context[@"__measure"] = ^double(NSString *text, id font) {
        SGLSEngine *strongSelf = weakSelf;
        if (!strongSelf) return 0;
        UIFont *ui = [strongSelf->_fonts uiFontForSpec:font];
        return [(text ?: @"") sizeWithAttributes:@{NSFontAttributeName: ui}].width;
    };
    _context[@"__metrics"] = ^NSArray *(id font) {
        SGLSEngine *strongSelf = weakSelf;
        if (!strongSelf) return @[@0, @0];
        UIFont *ui = [strongSelf->_fonts uiFontForSpec:font];
        return @[@(ui.ascender), @(fabs(ui.descender))];
    };
    _exception = nil;
    [_context evaluateScript:_source withSourceURL:[NSURL URLWithString:@"chroma://lockstyle/engine.js"]];
    _api = _context[@"ChromaLockStyle"];
    if (_exception) {
        SGLog(@"lock style engine: %@", _exception);
        return;
    }
    _version = [[_api objectForKeyedSubscript:@"version"] toInt32];
    JSValue *builtins = [_api objectForKeyedSubscript:@"builtins"];
    if (builtins.isArray) {
        NSMutableArray *names = [NSMutableArray array];
        for (id name in [builtins toArray]) if ([name isKindOfClass:NSString.class]) [names addObject:name];
        _builtins = names;
    }
    SGLog(@"lock style engine: version %ld, builtins %@", (long)_version, [_builtins componentsJoinedByString:@", "]);
}

- (NSInteger)version {
    return _version;
}

- (NSArray<NSString *> *)builtins {
    return _builtins;
}

- (UIImage *)renderCSS:(NSString *)css template:(NSString *)template data:(NSDictionary *)data width:(CGFloat)width height:(CGFloat)height problem:(NSString **)problem {
    if (problem) *problem = nil;
    if (width < 1 || height < 1) { if (problem) *problem = @"no size"; return nil; }
    if (css.length > kMaxCSS) { if (problem) *problem = @"the stylesheet is over 64 KB"; return nil; }
    if (template.length > kMaxTemplate) { if (problem) *problem = @"the template is over 8 KB"; return nil; }
    @synchronized (self) {
        if (!_api || _api.isUndefined) { if (problem) *problem = @"the engine did not load"; return nil; }
        _exception = nil;
        JSValue *answer = [_api invokeMethod:@"render" withArguments:@[css ?: @"", template ?: @"", data ?: @{}, @(width), @(height)]];
        if (_exception) { if (problem) *problem = _exception; return nil; }
        NSData *json = [[answer toString] dataUsingEncoding:NSUTF8StringEncoding];
        NSDictionary *out = json ? [NSJSONSerialization JSONObjectWithData:json options:0 error:NULL] : nil;
        if (![out isKindOfClass:NSDictionary.class]) { if (problem) *problem = @"the engine answered nothing"; return nil; }
        NSArray *problems = out[@"problems"];
        if (problems.count) { if (problem) *problem = [problems componentsJoinedByString:@", "]; return nil; }
        NSArray *list = out[@"list"];
        if (![list isKindOfClass:NSArray.class] || !list.count) { if (problem) *problem = @"nothing to draw"; return nil; }
        return [self paint:list width:width height:height];
    }
}

- (UIImage *)paint:(NSArray *)list width:(CGFloat)width height:(CGFloat)height {
    UIGraphicsImageRendererFormat *format = [UIGraphicsImageRendererFormat preferredFormat];
    format.scale = 2;
    format.opaque = NO;
    UIGraphicsImageRenderer *renderer = [[UIGraphicsImageRenderer alloc] initWithSize:CGSizeMake(width, height) format:format];
    return [renderer imageWithActions:^(UIGraphicsImageRendererContext *context) {
        SGLSPainter *painter = [[SGLSPainter alloc] initWithCover:NULL fonts:self->_fonts width:(NSUInteger)width height:(NSUInteger)height scale:2];
        SGLSLayer layer = [painter fullLayer];
        layer.context = context.CGContext;
        [painter items:list on:layer];
    }];
}

- (NSDictionary *)sampleOfKind:(NSString *)kind {
    @synchronized (self) {
        if (!_api || _api.isUndefined) return nil;
        _exception = nil;
        JSValue *sample = [_api invokeMethod:@"sample" withArguments:@[kind ?: @"line"]];
        if (_exception) return nil;
        id object = [sample toObject];
        return [object isKindOfClass:NSDictionary.class] ? object : nil;
    }
}

@end

NSString *SGLSEngineSource(void) {
    NSString *source = [NSUserDefaults.standardUserDefaults stringForKey:SGKeyLockStyleEngine];
    return source.length ? source : kFallbackEngine;
}
