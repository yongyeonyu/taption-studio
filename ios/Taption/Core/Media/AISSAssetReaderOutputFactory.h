#import <AVFoundation/AVFoundation.h>
#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

@interface AISSAssetReaderOutputFactory : NSObject

+ (nullable AVAssetReaderTrackOutput *)trackOutputForTrack:(AVAssetTrack *)track
                                            outputSettings:(NSDictionary<NSString *, id> *)outputSettings
                                         exceptionMessage:(NSString * _Nullable * _Nullable)exceptionMessage;

@end

NS_ASSUME_NONNULL_END
