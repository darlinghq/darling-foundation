/*
 This file is part of Darling.

 Copyright (C) 2019 Lubos Dolezel

 Darling is free software: you can redistribute it and/or modify
 it under the terms of the GNU General Public License as published by
 the Free Software Foundation, either version 3 of the License, or
 (at your option) any later version.

 Darling is distributed in the hope that it will be useful,
 but WITHOUT ANY WARRANTY; without even the implied warranty of
 MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
 GNU General Public License for more details.

 You should have received a copy of the GNU General Public License
 along with Darling.  If not, see <http://www.gnu.org/licenses/>.
*/

#import <Foundation/NSAppleScript.h>
#import <Foundation/NSAppleEventDescriptor.h>
#import <Foundation/NSData.h>
#import <Foundation/NSDictionary.h>
#import <Foundation/NSError.h>
#import <Foundation/NSLock.h>
#import <Foundation/NSProcessInfo.h>
#import <Foundation/NSString.h>
#import <Foundation/NSURL.h>
#import <Foundation/NSValue.h>
#import <CoreServices/CoreServices.h>
#import <OpenScripting/OpenScripting.h>
#include <dlfcn.h>
#include <pthread.h>

NSString *const NSAppleScriptErrorMessage = @"NSAppleScriptErrorMessage";
NSString *const NSAppleScriptErrorNumber = @"NSAppleScriptErrorNumber";
NSString *const NSAppleScriptErrorAppName = @"NSAppleScriptErrorAppName";
NSString *const NSAppleScriptErrorBriefMessage = @"NSAppleScriptErrorBriefMessage";
NSString *const NSAppleScriptErrorRange = @"NSAppleScriptErrorRange";

// NSAppleScript sits on the OSA calls of OpenScripting, on the generic scripting component. OpenScripting and the Component
// Manager (CarbonCore) link against Foundation, so Foundation can't link against them; their functions are looked up when a
// script is first compiled or loaded.
#define CARBONCORE_PATH "/System/Library/Frameworks/CoreServices.framework/Versions/A/Frameworks/CarbonCore.framework/Versions/A/CarbonCore"
#define OPENSCRIPTING_PATH "/System/Library/Frameworks/Carbon.framework/Versions/A/Frameworks/OpenScripting.framework/Versions/A/OpenScripting"

static struct {
    __typeof__(OpenDefaultComponent) *openDefaultComponent;
    __typeof__(OSALoad) *load;
    __typeof__(OSACompile) *compile;
    __typeof__(OSAExecute) *execute;
    __typeof__(OSAExecuteEvent) *executeEvent;
    __typeof__(OSADispose) *dispose;
    __typeof__(OSAGetSource) *getSource;
    __typeof__(OSACoerceToDesc) *coerceToDesc;
    __typeof__(OSAScriptError) *scriptError;
    __typeof__(OSAGetStorageType) *getStorageType;
    // the one instance of the generic scripting component that all scripts share
    ComponentInstance component;
} osa;

// The instance is not thread safe, so every use of it holds this lock
static NSRecursiveLock *osaLock;

static void openOSA(void)
{
    osaLock = [[NSRecursiveLock alloc] init];
    void *carbonCore = dlopen(CARBONCORE_PATH, RTLD_LAZY | RTLD_GLOBAL);
    void *openScripting = dlopen(OPENSCRIPTING_PATH, RTLD_LAZY | RTLD_GLOBAL);
    if (carbonCore == NULL || openScripting == NULL)
        return;
    osa.openDefaultComponent = dlsym(carbonCore, "OpenDefaultComponent");
    osa.load = dlsym(openScripting, "OSALoad");
    osa.compile = dlsym(openScripting, "OSACompile");
    osa.execute = dlsym(openScripting, "OSAExecute");
    osa.executeEvent = dlsym(openScripting, "OSAExecuteEvent");
    osa.dispose = dlsym(openScripting, "OSADispose");
    osa.getSource = dlsym(openScripting, "OSAGetSource");
    osa.coerceToDesc = dlsym(openScripting, "OSACoerceToDesc");
    osa.scriptError = dlsym(openScripting, "OSAScriptError");
    osa.getStorageType = dlsym(openScripting, "OSAGetStorageType");
    if (osa.openDefaultComponent && osa.load && osa.compile && osa.execute && osa.executeEvent && osa.dispose &&
        osa.getSource && osa.coerceToDesc && osa.scriptError && osa.getStorageType)
        osa.component = osa.openDefaultComponent(kOSAComponentType, kOSAGenericScriptingComponentSubtype);
}

static BOOL loadOSA(void)
{
    static pthread_once_t once = PTHREAD_ONCE_INIT;
    pthread_once(&once, openOSA);
    return osa.component != NULL;
}

// A descriptor that takes over the data of an AEDesc
static NSAppleEventDescriptor *descriptorTaking(const AEDesc *desc)
{
    return [[[NSAppleEventDescriptor alloc] initWithAEDescNoCopy:desc] autorelease];
}

static NSAppleEventDescriptor *errorPart(OSType selector, DescType type)
{
    AEDesc desc = { typeNull, NULL };
    if (osa.scriptError(osa.component, selector, type, &desc) != noErr)
        return nil;
    return descriptorTaking(&desc);
}

static void setErrorNumber(NSDictionary **errorInfo, OSStatus number)
{
    if (errorInfo != NULL)
        *errorInfo = [NSDictionary dictionaryWithObject:[NSNumber numberWithInt:number] forKey:NSAppleScriptErrorNumber];
}

// The error dictionary of a failed OSA call: for a script error, what OSAScriptError tells about it
static void setOSAError(NSDictionary **errorInfo, OSAError err)
{
    if (errorInfo == NULL)
        return;
    if (err != errOSAScriptError) {
        setErrorNumber(errorInfo, err);
        return;
    }
    NSMutableDictionary *info = [NSMutableDictionary dictionary];
    NSString *message = [errorPart(kOSAErrorMessage, typeUnicodeText) stringValue];
    if (message != nil)
        [info setObject:message forKey:NSAppleScriptErrorMessage];
    NSString *brief = [errorPart(kOSAErrorBriefMessage, typeUnicodeText) stringValue];
    if (brief != nil)
        [info setObject:brief forKey:NSAppleScriptErrorBriefMessage];
    NSAppleEventDescriptor *number = errorPart(kOSAErrorNumber, typeSInt32);
    if (number != nil)
        [info setObject:[NSNumber numberWithInt:[number int32Value]] forKey:NSAppleScriptErrorNumber];
    NSAppleEventDescriptor *range = [errorPart(kOSAErrorRange, typeOSAErrorRange) coerceToDescriptorType:typeAERecord];
    if (range != nil) {
        NSInteger start = [[range descriptorForKeyword:keyOSASourceStart] int32Value];
        NSInteger end = [[range descriptorForKeyword:keyOSASourceEnd] int32Value];
        [info setObject:[NSValue valueWithRange:NSMakeRange(start, end > start ? end - start : 0)] forKey:NSAppleScriptErrorRange];
    }
    // the application that reported the error; the current process is this one
    NSAppleEventDescriptor *app = errorPart(kOSAErrorApp, typeWildCard);
    NSString *appName = [app descriptorType] == typeProcessSerialNumber ? [[NSProcessInfo processInfo] processName] : [app stringValue];
    if (appName != nil)
        [info setObject:appName forKey:NSAppleScriptErrorAppName];
    *errorInfo = info;
}

// The descriptor of a script value, which is disposed of; a null descriptor when there is no value
static NSAppleEventDescriptor *takeValue(OSAID value, NSDictionary **errorInfo)
{
    if (value == kOSANullScript)
        return [NSAppleEventDescriptor nullDescriptor];
    AEDesc desc = { typeNull, NULL };
    OSAError err = osa.coerceToDesc(osa.component, value, typeWildCard, kOSAModeNull, &desc);
    osa.dispose(osa.component, value);
    if (err != noErr) {
        setOSAError(errorInfo, err);
        return nil;
    }
    return descriptorTaking(&desc);
}

@implementation NSAppleScript

- (instancetype)initWithSource:(NSString *)source {
    self = [super init];
    if (self) {
        _source = [source copy];
    }
    return self;
}

// The file holds stored script data (a compiled script) or source text; either is compiled or loaded at once.
- (instancetype)initWithContentsOfURL:(NSURL *)url error:(NSDictionary **)errorInfo {
    self = [super init];
    if (self == nil)
        return nil;
    NSError *readError = nil;
    NSData *data = url != nil ? [NSData dataWithContentsOfURL:url options:0 error:&readError] : nil;
    if (data == nil) {
        setErrorNumber(errorInfo, fnfErr);
        [self release];
        return nil;
    }
    _url = [url copy];
    if (!loadOSA()) {
        setErrorNumber(errorInfo, errOSACantOpenComponent);
        [self release];
        return nil;
    }

    NSAppleEventDescriptor *stored = [NSAppleEventDescriptor descriptorWithDescriptorType:typeOSAGenericStorage data:data];
    DescType storage = 0;
    BOOL ok;
    if (osa.getStorageType([stored aeDesc]->dataHandle, &storage) == noErr) {
        OSAID script = kOSANullScript;
        [osaLock lock];
        OSAError err = osa.load(osa.component, [stored aeDesc], kOSAModeNull, &script);
        if (err != noErr)
            setOSAError(errorInfo, err);
        [osaLock unlock];
        ok = err == noErr;
        _scriptID = script;
    } else {
        NSString *source = [[[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding] autorelease];
        if (source == nil)
            source = [[[NSString alloc] initWithData:data encoding:NSMacOSRomanStringEncoding] autorelease];
        _source = [source copy];
        ok = [self compileAndReturnError:errorInfo];
    }
    if (!ok) {
        [self release];
        return nil;
    }
    return self;
}

- (void)dealloc {
    if (_scriptID != kOSANullScript) {
        [osaLock lock];
        osa.dispose(osa.component, (OSAID) _scriptID);
        [osaLock unlock];
    }
    [_source release];
    [_url release];
    [super dealloc];
}

// The source of a loaded script is the one its component gives
- (NSString *)source {
    if (_source == nil && _scriptID != kOSANullScript) {
        AEDesc desc = { typeNull, NULL };
        [osaLock lock];
        if (osa.getSource(osa.component, (OSAID) _scriptID, typeUnicodeText, &desc) == noErr)
            _source = [[descriptorTaking(&desc) stringValue] copy];
        [osaLock unlock];
    }
    return [[_source retain] autorelease];
}

- (BOOL)isCompiled {
    return _scriptID != kOSANullScript;
}

- (BOOL)compileAndReturnError:(NSDictionary **)errorInfo {
    if (_scriptID != kOSANullScript)
        return YES;
    if (!loadOSA()) {
        setErrorNumber(errorInfo, errOSACantOpenComponent);
        return NO;
    }
    NSAppleEventDescriptor *text = [NSAppleEventDescriptor descriptorWithString:_source != nil ? _source : @""];
    OSAID script = kOSANullScript;
    [osaLock lock];
    // a script context, which keeps its properties between runs and takes events
    OSAError err = osa.compile(osa.component, [text aeDesc], kOSAModeCompileIntoContext, &script);
    if (err != noErr)
        setOSAError(errorInfo, err);
    else
        _scriptID = script;
    [osaLock unlock];
    return err == noErr;
}

- (NSAppleEventDescriptor *)executeAndReturnError:(NSDictionary **)errorInfo {
    if (![self compileAndReturnError:errorInfo])
        return nil;
    NSAppleEventDescriptor *result = nil;
    OSAID value = kOSANullScript;
    [osaLock lock];
    OSAError err = osa.execute(osa.component, (OSAID) _scriptID, kOSANullScript, kOSAModeNull, &value);
    if (err != noErr)
        setOSAError(errorInfo, err);
    else
        result = takeValue(value, errorInfo);
    [osaLock unlock];
    return result;
}

- (NSAppleEventDescriptor *)executeAppleEvent:(NSAppleEventDescriptor *)event error:(NSDictionary **)errorInfo {
    if (![self compileAndReturnError:errorInfo])
        return nil;
    NSAppleEventDescriptor *result = nil;
    OSAID value = kOSANullScript;
    [osaLock lock];
    OSAError err = osa.executeEvent(osa.component, [event aeDesc], (OSAID) _scriptID, kOSAModeNull, &value);
    if (err != noErr)
        setOSAError(errorInfo, err);
    else
        result = takeValue(value, errorInfo);
    [osaLock unlock];
    return result;
}

// A copy is a new, uncompiled script of the same source
- (id)copyWithZone:(NSZone *)zone {
    return [[[self class] allocWithZone:zone] initWithSource:[self source]];
}

@end
