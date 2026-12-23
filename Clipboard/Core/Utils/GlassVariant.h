//
//  GlassVariant.h
//  Clipboard
//
//  Created by crown on 2026/12/23
//

#import <AppKit/AppKit.h>

// 私有键可能随系统变化，Swift 无法捕获 KVC 的 Objective-C 异常
static inline NSNumber * _Nullable DefaultGlassVariant(NSView * _Nonnull view) {
    @try {
        id value = [view valueForKey:@"_variant"];
        return [value isKindOfClass:NSNumber.class] ? value : nil;
    } @catch (NSException *exception) {
        return nil;
    }
}

static inline BOOL SetGlassVariant(NSView * _Nonnull view, NSInteger variant) {
    @try {
        [view setValue:@(variant) forKey:@"_variant"];
        return [[view valueForKey:@"_variant"] isEqual:@(variant)];
    } @catch (NSException *exception) {
        return NO;
    }
}
