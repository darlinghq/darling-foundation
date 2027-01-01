/*
 * Copyright (C) 2027 Lubos Dolezel
 *
 * Darling is free software: you can redistribute it and/or modify
 * it under the terms of the GNU General Public License as published by
 * the Free Software Foundation, either version 3 of the License, or
 * (at your option) any later version.
 */
#import <Foundation/NSSpellServer.h>
#import <Foundation/NSString.h>
#import <objc/runtime.h>

NSString *const NSGrammarRange = @"NSGrammarRange";
NSString *const NSGrammarUserDescription = @"NSGrammarUserDescription";
NSString *const NSGrammarCorrections = @"NSGrammarCorrections";

@implementation NSSpellServer

- (void)dealloc
{
    objc_storeWeak((id *)&_delegate, nil);
    [super dealloc];
}

- (id<NSSpellServerDelegate>)delegate
{
    return objc_loadWeak((id *)&_delegate);
}

- (void)setDelegate:(id<NSSpellServerDelegate>)delegate
{
    objc_storeWeak((id *)&_delegate, delegate);
}

- (BOOL)isWordInUserDictionaries:(NSString *)word caseSensitive:(BOOL)caseSensitive
{
    // Foundation has no user spelling dictionaries to query.
    return NO;
}

- (BOOL)registerLanguage:(NSString *)language byVendor:(NSString *)vendor
{
    // There is no spelling-service registration mechanism.
    return NO;
}

- (void)run
{
    // No languages can be registered, so there is no request source to run.
}

@end
