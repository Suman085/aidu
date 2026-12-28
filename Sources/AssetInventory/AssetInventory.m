#import "AssetInventory.h"
#import <dlfcn.h>

/// The one method asked for, declared so the compiler knows its shape.
@interface NSObject (AiduAssetInventory)
+ (nullable id)generateInformationWithError:(NSError **)error;
@end

NSData *_Nullable AiduAssetInventory(void) {
    @try {
        if (!dlopen("/System/Library/PrivateFrameworks/UnifiedAssetFramework.framework/UnifiedAssetFramework", RTLD_NOW)) {
            return nil;
        }
        Class manager = NSClassFromString(@"UAFAssetSetManager");
        if (![manager respondsToSelector:@selector(generateInformationWithError:)]) return nil;
        NSError *error = nil;
        id answer = [manager generateInformationWithError:&error];
        if ([answer isKindOfClass:NSString.class]) return [answer dataUsingEncoding:NSUTF8StringEncoding];
        if ([answer isKindOfClass:NSData.class]) return answer;
        if ([NSJSONSerialization isValidJSONObject:answer]) {
            return [NSJSONSerialization dataWithJSONObject:answer options:0 error:nil];
        }
        return nil;
    } @catch (NSException *exception) {
        return nil;
    }
}
