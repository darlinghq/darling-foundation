// Searching without NSLiteralSearch finds canonically equivalent text; paths and key paths are still split by
// UTF-16 units (observing and expressions do not split such a key path). The expected values were measured on macOS 26.
// CFLAGS: -framework Foundation
#import <Foundation/Foundation.h>

#define U(...) ({ const unichar u_[] = {__VA_ARGS__}; [NSString stringWithCharacters:u_ length:sizeof u_ / sizeof *u_]; })
#define CHECK(expr, want) do { long got_ = (long)(expr); if (got_ == (long)(want)) printf("PASS line %d\n", __LINE__); \
    else { printf("FAIL line %d: got %ld, want %ld\n", __LINE__, got_, (long)(want)); failures++; } } while (0)
// location * 100 + length, or -1
#define RANGE(r) ({ NSRange r_ = (r); r_.location == NSNotFound ? -1L : (long)(r_.location * 100 + r_.length); })
#define LIKE(op, pattern, string) [[NSPredicate predicateWithFormat:@"SELF " op @" %@", pattern] evaluateWithObject:string]

// A mutable string that only has the primitive methods, so that NSMutableString's own replacing runs.
@interface Primitive : NSMutableString
{
    NSMutableString *_storage;
}
- (id)initWithText:(NSString *)text;
@end

@implementation Primitive
- (id)initWithText:(NSString *)text
{
    if ((self = [super init])) _storage = [text mutableCopy];
    return self;
}
- (void)dealloc { [_storage release]; [super dealloc]; }
- (NSUInteger)length { return [_storage length]; }
- (unichar)characterAtIndex:(NSUInteger)index { return [_storage characterAtIndex:index]; }
- (void)replaceCharactersInRange:(NSRange)range withString:(NSString *)string
{
    [_storage replaceCharactersInRange:range withString:string];
}
@end

@interface Observer : NSObject
{
@public
    int count;
}
@end

@implementation Observer
- (void)observeValueForKeyPath:(NSString *)keyPath ofObject:(id)object change:(NSDictionary *)change context:(void *)context
{
    count++;
}
@end

// Says which key the last part of a key path was.
@interface Recorder : NSObject
{
@public
    NSString *key;
}
@end

@implementation Recorder
- (id)valueForKey:(NSString *)name { return [name isEqualToString:@"a"] ? self : (id)[NSNumber numberWithInt:5]; }
- (BOOL)validateValue:(id *)value forKey:(NSString *)name error:(NSError **)error
{
    key = [[name copy] autorelease];
    return YES;
}
@end

int main(void)
{
    int failures = 0;
    NSAutoreleasePool *pool = [[NSAutoreleasePool alloc] init];
    NSString *pre = U(0xe9), *dec = U('e', 0x301);
    NSString *inDec = U('x', 'e', 0x301, 'y'), *inPre = U('x', 0xe9, 'y');

    CHECK(RANGE([inDec rangeOfString:pre]), 102);
    CHECK(RANGE([inPre rangeOfString:dec]), 101);
    CHECK(RANGE([inDec rangeOfString:U(0xc9) options:NSCaseInsensitiveSearch]), 102);
    CHECK(RANGE([inDec rangeOfString:pre options:NSBackwardsSearch]), 102);
    CHECK(RANGE([inDec rangeOfString:pre options:NSAnchoredSearch]), -1);
    CHECK(RANGE([dec rangeOfString:pre options:NSAnchoredSearch]), 2);
    CHECK(RANGE([inDec rangeOfString:pre options:NSLiteralSearch]), -1);
    CHECK(RANGE([inDec rangeOfString:@"e"]), -1);
    CHECK(RANGE([inPre rangeOfString:@"e"]), -1);
    CHECK(RANGE([inDec rangeOfString:@"e" options:NSLiteralSearch]), 101);
    CHECK(RANGE([inDec rangeOfString:pre options:0 range:NSMakeRange(2, 2)]), -1);
    CHECK(RANGE([inDec rangeOfString:@"e" options:0 range:NSMakeRange(0, 2)]), 101);
    CHECK(RANGE([inDec rangeOfString:@""]), -1);

    CHECK([inDec containsString:pre], YES);
    CHECK([inPre containsString:dec], YES);
    CHECK([inDec localizedCaseInsensitiveContainsString:U(0xc9)], YES);
    CHECK([[inDec componentsSeparatedByString:pre] count], 2);
    CHECK([[inDec stringByReplacingOccurrencesOfString:pre withString:@""] length], 2);
    Primitive *primitive = [[[Primitive alloc] initWithText:U('e', 0x301, '-', 'e', 0x301, '-')] autorelease];
    CHECK([primitive replaceOccurrencesOfString:pre withString:@"Q" options:0 range:NSMakeRange(0, 6)], 2);
    CHECK([primitive isEqualToString:@"Q-Q-"], YES);
    // Backwards, the later occurrences are replaced first, so the earlier ones do not move.
    Primitive *backwards = [[[Primitive alloc] initWithText:@"aa-aa-"] autorelease];
    CHECK([backwards replaceOccurrencesOfString:@"aa" withString:@"b" options:NSBackwardsSearch range:NSMakeRange(0, 6)], 2);
    CHECK([backwards isEqualToString:@"b-b-"], YES);
    backwards = [[[Primitive alloc] initWithText:@"a-a-a"] autorelease];
    CHECK([backwards replaceOccurrencesOfString:@"a" withString:@"XX" options:NSBackwardsSearch range:NSMakeRange(0, 5)], 3);
    CHECK([backwards isEqualToString:@"XX-XX-XX"], YES);
    NSScanner *scanner = [NSScanner scannerWithString:inDec];
    [scanner scanString:@"x" intoString:NULL];
    CHECK([scanner scanString:pre intoString:NULL], YES);
    CHECK([scanner scanLocation], 3);

    CHECK(LIKE(@"CONTAINS", pre, inDec), YES);
    CHECK(LIKE(@"BEGINSWITH", pre, dec), YES);
    CHECK(LIKE(@"ENDSWITH", dec, pre), YES);
    CHECK(LIKE(@"CONTAINS[c]", U(0xc9), inDec), YES);
    CHECK(LIKE(@"CONTAINS[n]", pre, inDec), NO);
    CHECK(LIKE(@"LIKE", pre, dec), YES);
    CHECK(LIKE(@"LIKE", dec, pre), YES);
    CHECK(LIKE(@"LIKE[c]", U(0xc9), dec), YES);
    CHECK(LIKE(@"LIKE", @"?", dec), YES);
    CHECK(LIKE(@"LIKE[n]", pre, dec), NO);
    CHECK(LIKE(@"==", pre, dec), NO);

    // A separator that carries a combining mark is part of a longer character, except in paths and key paths.
    NSString *comma = U('a', ',', 0x301, 'b'), *path = U('a', '/', 0x301, 'b'), *keyPath = U('a', '.', 0x301, 'b');
    NSString *marked = U(0x301, 'b');
    CHECK(RANGE([comma rangeOfString:@","]), -1);
    CHECK([[comma componentsSeparatedByString:@","] count], 1);
    CHECK([[path pathComponents] count], 2);
    CHECK([[[U('~', '/', 0x301, 'b') stringByExpandingTildeInPath] lastPathComponent] length], 2);
    CHECK([[[U('~', '/', 0x301, 'b') stringByExpandingTildeInPath] pathComponents] count],
          [[NSHomeDirectory() pathComponents] count] + 1);

    NSMutableDictionary *inner = [NSMutableDictionary dictionaryWithObject:@7 forKey:marked];
    NSDictionary *outer = [NSDictionary dictionaryWithObject:inner forKey:@"a"];
    CHECK([[outer valueForKeyPath:keyPath] intValue], 7);
    [outer setValue:@8 forKeyPath:keyPath];
    CHECK([[inner objectForKey:marked] intValue], 8);
    id value = @9;
    CHECK([outer validateValue:&value forKeyPath:keyPath error:NULL], YES);
    Recorder *recorder = [[[Recorder alloc] init] autorelease];
    CHECK([[recorder valueForKeyPath:keyPath] intValue], 5);
    [recorder validateValue:&value forKeyPath:keyPath error:NULL];
    CHECK([recorder->key isEqualToString:marked], YES);
    NSExpression *expression = [NSExpression expressionForKeyPath:keyPath];
    // An expression takes such a key path for a single key.
    CHECK([expression expressionValueWithObject:outer context:nil] == nil, YES);
    Observer *observer = [[[Observer alloc] init] autorelease];
    [outer addObserver:observer forKeyPath:keyPath options:0 context:NULL];
    [inner setValue:@10 forKey:marked];
    [outer removeObserver:observer forKeyPath:keyPath];
    CHECK(observer->count, 0);
    [inner setObject:[NSMutableArray arrayWithObject:@1] forKey:marked];
    CHECK([[outer mutableArrayValueForKeyPath:keyPath] count], 1);
    [inner setObject:[NSMutableSet setWithObject:@1] forKey:marked];
    CHECK([[outer mutableSetValueForKeyPath:keyPath] count], 1);
    [inner setObject:[NSMutableOrderedSet orderedSetWithObject:@1] forKey:marked];
    CHECK([[outer mutableOrderedSetValueForKeyPath:keyPath] count], 1);

    printf(failures ? "FAILED %d\n" : "PASSED\n", failures);
    [pool drain];
    return failures != 0;
}
