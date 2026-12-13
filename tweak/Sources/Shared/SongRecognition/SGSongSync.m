#import "Core/SGCore.h"
#import "SGSongSync.h"

enum { kAskGap = 4 };                   // seconds between Shazam asks
static const double kMatchLife = 8;     // how long a match keeps pulling the clock
static const double kSyncGap = 3;       // seconds between sync asks
enum { kAskRing = 4 };

@implementation SGSongSync {
    double _base;
    double _baseTime;
    double _cruise;
    double _slew;
    double _slewUntil;
    double _waveRate;
    BOOL _hasCand;
    double _candPos;
    double _candTime;
    double _candSure;
    double _chainStart;
    double _aloneSince;
    BOOL _waiting;
    BOOL _skipReferee;
    BOOL _asking;
    double _waitSince;
    double _askedAt[kAskRing];
    double _lastAsk;
    BOOL _hasMatch;
    double _matchPos;
    double _matchTime;
    double _unsureSince;
    double _tapAt;
    double _lastWaveAt;
    int _lockedSteps;
    double _steadyPos;
    double _steadyAt;
    BOOL _leashed;
    double _leashedAt;
    double _nextCheck;
    double _checkEvery;
    BOOL _hasCandB;
    double _candBPos;
    double _candBTime;
    BOOL _syncMatching;
    BOOL _syncStepped;
    BOOL _syncFirm;
    BOOL _syncAnswered;
    BOOL _syncTwice;
    BOOL _syncNoWord;
    BOOL _syncAskedAgain;
    double _syncStart;
    double _syncFirmPos;
    double _syncFirmTime;
    double _syncFirmSince;
    double _syncPos;
    double _syncPosTime;
    BOOL _following;
    BOOL _automatic;
    BOOL _waveform;
    BOOL _syncing;
    void (^_matching)(double);
    void (^_synced)(double);
    BOOL (^_ask)(double, double);
    double _askSeconds;
    void (^_seed)(NSArray<NSNumber *> *, NSArray<NSNumber *> *);
    void (^_log)(NSString *);
}

- (instancetype)initWithPosition:(double)position at:(double)time rate:(double)rate {
    self = [super init];
    if (!self) return nil;
    _base = position;
    _baseTime = time;
    _cruise = rate;
    _askSeconds = 8;
    _waiting = YES;
    _waitSince = time;
    _checkEvery = 1;
    return self;
}

- (double)positionAt:(double)time {
    double rate = self.rate;
    return _base + (time - _baseTime) * rate;
}

- (double)rate {
    if (_slew != 0 && _slewUntil > _baseTime) return _cruise + _slew;
    return _cruise;
}

- (BOOL)following { return _following; }
- (BOOL)syncing { return _syncing; }
- (BOOL)automatic { return _automatic; }
- (void)setAutomatic:(BOOL)automatic { _automatic = automatic; }
- (BOOL)waveform { return _waveform; }
- (void)setWaveform:(BOOL)waveform { _waveform = waveform; }
- (void (^)(double))matching { return _matching; }
- (void)setMatching:(void (^)(double))matching { _matching = matching; }
- (void (^)(double))synced { return _synced; }
- (void)setSynced:(void (^)(double))synced { _synced = synced; }
- (BOOL (^)(double, double))ask { return _ask; }
- (void)setAsk:(BOOL (^)(double, double))ask { _ask = ask; }
- (double)askSeconds { return _askSeconds; }
- (void)setAskSeconds:(double)askSeconds { _askSeconds = askSeconds; }
- (void (^)(NSArray<NSNumber *> *, NSArray<NSNumber *> *))seed { return _seed; }
- (void)setSeed:(void (^)(NSArray<NSNumber *> *, NSArray<NSNumber *> *))seed { _seed = seed; }
- (void (^)(NSString *))log { return _log; }
- (void)setLog:(void (^)(NSString *))log { _log = log; }

- (void)say:(NSString *)line {
    SGLog(@"song sync: %@", line);
    if (_log) _log(line);
}

- (void)rebase:(double)position to:(double)time cruise:(double)cruise slew:(double)slew until:(double)until {
    _base = position;
    _baseTime = time;
    _cruise = cruise;
    _slew = slew;
    _slewUntil = until;
    _waiting = NO;
}

- (void)jumpTo:(double)position at:(double)time why:(NSString *)why {
    [self rebase:position to:time cruise:_cruise slew:0 until:time];
    _following = YES;
    [self say:[NSString stringWithFormat:@"jump to %.2f: %@", position, why]];
}

- (BOOL)ask:(NSInteger)kind at:(double)time seconds:(double)seconds {
    if (time - _lastAsk < kAskGap) return NO;
    _lastAsk = time;
    _asking = YES;
    _askedAt[(NSUInteger)kind % kAskRing] = time;
    if (_ask) return _ask([self positionAt:time], seconds);
    return NO;
}

- (BOOL)ask:(NSInteger)kind at:(double)time {
    return [self ask:kind at:time seconds:_askSeconds];
}

- (BOOL)backed:(double)back at:(double)time {
    if (back <= 0) return NO;
    // The waveform stepped back: the clock had run ahead, so pull it back by the step.
    _base -= back;
    _baseTime = time;
    _steadyPos = [self positionAt:time];
    _steadyAt = time;
    [self say:[NSString stringWithFormat:@"backed %.2f", back]];
    return YES;
}

- (void)addWave:(SGWaveFrame)wave at:(double)time {
    _lastWaveAt = time;
    if (!_waveform) return;
    double here = [self positionAt:time];
    double delta = wave.position - here;
    if (fabs(delta) > 2) {
        _slew = MAX(-0.25, MIN(0.25, delta / 2));
        _slewUntil = time + 2;
    }
}

- (void)addMatch:(double)position at:(double)time {
    _hasMatch = YES;
    _matchPos = position;
    _matchTime = time;
    if (_matching) _matching(position);
}

- (void)matchFailed {
    _hasMatch = NO;
    _unsureSince = 0;
}

- (void)addTap:(double)position at:(double)time {
    _tapAt = time;
    [self jumpTo:position at:time why:@"tap"];
}

- (void)followShazam:(double)position at:(double)time {
    [self addMatch:position at:time];
    [self jumpTo:position at:time why:@"shazam"];
}

- (void)tick:(double)time {
    if (_hasMatch && time - _matchTime < kMatchLife) {
        double wanted = _matchPos + (time - _matchTime);
        double here = [self positionAt:time];
        double delta = wanted - here;
        if (fabs(delta) > 0.5) {
            _slew = MAX(-0.35, MIN(0.35, delta));
            _slewUntil = time + 1;
        }
    }
    if (_syncing) [self syncAt:time];
}

- (void)syncAt:(double)time {
    if (!_syncing) return;
    if (time - _syncStart > 60) {
        [self syncEnd:1 at:time why:@"took too long"];
        return;
    }
    if (!_syncAskedAgain && time - _syncStart > kSyncGap) {
        _syncAskedAgain = [self ask:1 at:time];
    }
}

- (void)syncWave:(SGWaveFrame)wave at:(double)time {
    _syncStepped = YES;
    _syncPos = wave.position;
    _syncPosTime = time;
    [self syncCheck:time];
}

- (void)syncMatch:(double)position at:(double)time {
    _syncMatching = YES;
    _syncAnswered = YES;
    if (_syncStepped && fabs(position - _syncPos) < 2 && !_syncFirm) {
        _syncFirm = YES;
        _syncFirmPos = position;
        _syncFirmTime = time;
        _syncFirmSince = time;
        _syncTwice = YES;
    } else if (!_syncStepped) {
        _syncPos = position;
        _syncPosTime = time;
    }
    [self syncCheck:time];
}

- (void)syncCheck:(double)time {
    if (!_syncFirm) return;
    if (time - _syncFirmSince > 1) [self syncTo:_syncFirmPos at:time why:@"waveform and shazam agreed"];
}

- (void)syncTo:(double)position at:(double)time why:(NSString *)why {
    [self jumpTo:position at:time why:why];
    if (_synced) _synced(position);
    if (!_automatic) [self syncEnd:0 at:time why:why];
}

- (void)syncEnd:(NSInteger)reason at:(double)time why:(NSString *)why {
    _syncing = NO;
    [self say:[NSString stringWithFormat:@"sync end %ld: %@", (long)reason, why]];
    if (_synced) _synced([self positionAt:time]);
}

@end
