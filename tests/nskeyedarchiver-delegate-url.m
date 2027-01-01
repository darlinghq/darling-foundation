// CFLAGS: -framework Foundation
// Copyright (C) 2027 Darling contributors
//
// The way WebKit archives URLs: the archiver's delegate wraps each NSURL in a subclass that writes its bytes with
// -encodeBytes:length:, and the unarchiver's delegate unwraps it. Secure coding. Manual reference counting.
#import <Foundation/Foundation.h>
#include <stdio.h>

@interface Wrapper : NSURL <NSSecureCoding> { @public NSURL *wrapped; } @end
@implementation Wrapper
+ (BOOL)supportsSecureCoding { return YES; }
- (id)initWithURL:(NSURL *)url
{
    if ((self = [super initWithString:@""]))
        wrapped = [url retain];
    return self;
}
- (void)encodeWithCoder:(NSCoder *)coder
{
    NSData *bytes = [[wrapped absoluteString] dataUsingEncoding:NSUTF8StringEncoding];
    [coder encodeBytes:[bytes bytes] length:[bytes length]];
}
- (id)initWithCoder:(NSCoder *)coder
{
    if ((self = [super initWithString:@""]))
    {
        NSUInteger length = 0;
        void *bytes = [coder decodeBytesWithReturnedLength:&length];
        NSString *string = [[[NSString alloc] initWithBytes:bytes length:length
                                                   encoding:NSUTF8StringEncoding] autorelease];
        wrapped = [[NSURL alloc] initWithString:string];
    }
    return self;
}
- (void)dealloc
{
    [wrapped release];
    [super dealloc];
}
@end

@interface Delegate : NSObject <NSKeyedArchiverDelegate, NSKeyedUnarchiverDelegate> { @public int wrapped, unwrapped; } @end
@implementation Delegate
- (id)archiver:(NSKeyedArchiver *)archiver willEncodeObject:(id)object
{
    if (![object isKindOfClass:[NSURL class]])
        return object;
    wrapped++;
    return [[[Wrapper alloc] initWithURL:object] autorelease];
}
// The delegate takes over the reference to object and returns one of its own.
- (id)unarchiver:(NSKeyedUnarchiver *)unarchiver didDecodeObject:(id)object
{
    if (![object isKindOfClass:[Wrapper class]])
        return object;
    unwrapped++;
    id url = [((Wrapper *)object)->wrapped retain];
    [object release];
    return url;
}
@end

int main(void)
{
    NSAutoreleasePool *pool = [[NSAutoreleasePool alloc] init];
    NSURL *url = [NSURL URLWithString:@"https://example.org/a%20b?q=1#f"];
    NSDictionary *original = [NSDictionary dictionaryWithObjectsAndKeys:url, @"first", url, @"second", nil];
    Delegate *delegate = [[[Delegate alloc] init] autorelease];

    NSKeyedArchiver *archiver = [[[NSKeyedArchiver alloc] initRequiringSecureCoding:YES] autorelease];
    [archiver setDelegate:delegate];
    [archiver encodeObject:original forKey:NSKeyedArchiveRootObjectKey];
    [archiver finishEncoding];
    [archiver setDelegate:nil];

    NSKeyedUnarchiver *unarchiver =
        [[[NSKeyedUnarchiver alloc] initForReadingFromData:[archiver encodedData] error:NULL] autorelease];
    [unarchiver setDecodingFailurePolicy:NSDecodingFailurePolicyRaiseException];
    [unarchiver setDelegate:delegate];
    NSSet *classes = [NSSet setWithObjects:[NSDictionary class], [NSString class], [NSURL class], nil];
    NSDictionary *result = [unarchiver decodeObjectOfClasses:classes forKey:NSKeyedArchiveRootObjectKey];
    [unarchiver finishDecoding];
    [unarchiver setDelegate:nil];

    BOOL ok = delegate->wrapped == 1 && delegate->unwrapped == 1 && [result isEqual:original] &&
              ![[result objectForKey:@"first"] isKindOfClass:[Wrapper class]] &&
              [result objectForKey:@"first"] == [result objectForKey:@"second"];
    printf(ok ? "PASS\n" : "FAIL wrapped %d, unwrapped %d, result %s\n", delegate->wrapped, delegate->unwrapped,
           [[result description] UTF8String]);
    [pool drain];
    return !ok;
}
