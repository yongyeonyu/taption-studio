#import "AISSAssetReaderOutputFactory.h"

@implementation AISSAssetReaderOutputFactory

+ (nullable AVAssetReaderTrackOutput *)trackOutputForTrack:(AVAssetTrack *)track
                                            outputSettings:(NSDictionary<NSString *,id> *)outputSettings
                                         exceptionMessage:(NSString * _Nullable * _Nullable)exceptionMessage
{
    @try {
        return [[AVAssetReaderTrackOutput alloc] initWithTrack:track outputSettings:outputSettings];
    } @catch (NSException *exception) {
        if (exceptionMessage != NULL) {
            *exceptionMessage = exception.reason ?: exception.name;
        }
        return nil;
    }
}

@end
