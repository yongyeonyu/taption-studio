#import <AVFoundation/AVFoundation.h>
#import <XCTest/XCTest.h>

#import "OfflineNoiseReductionPrototypeBridge.h"

@interface OfflineNoiseReductionPrototypeBridgeTests : XCTestCase
@end

static void AISSAppendUInt16LE(NSMutableData *data, uint16_t value) {
    uint16_t littleEndianValue = CFSwapInt16HostToLittle(value);
    [data appendBytes:&littleEndianValue length:sizeof(littleEndianValue)];
}

static void AISSAppendUInt32LE(NSMutableData *data, uint32_t value) {
    uint32_t littleEndianValue = CFSwapInt32HostToLittle(value);
    [data appendBytes:&littleEndianValue length:sizeof(littleEndianValue)];
}

static NSURL *AISSWrite48kMonoWAVFixture(XCTestCase *testCase) {
    enum {
        sampleRate = 48000,
        sampleCount = 1440,
        channelCount = 1,
        bitsPerSample = 16
    };
    NSMutableData *data = [NSMutableData data];
    uint32_t dataSize = sampleCount * sizeof(int16_t);
    uint32_t byteRate = sampleRate * channelCount * (bitsPerSample / 8);
    uint16_t blockAlign = channelCount * (bitsPerSample / 8);
    [data appendBytes:"RIFF" length:4];
    AISSAppendUInt32LE(data, 36 + dataSize);
    [data appendBytes:"WAVE" length:4];
    [data appendBytes:"fmt " length:4];
    AISSAppendUInt32LE(data, 16);
    AISSAppendUInt16LE(data, 1);
    AISSAppendUInt16LE(data, channelCount);
    AISSAppendUInt32LE(data, sampleRate);
    AISSAppendUInt32LE(data, byteRate);
    AISSAppendUInt16LE(data, blockAlign);
    AISSAppendUInt16LE(data, bitsPerSample);
    [data appendBytes:"data" length:4];
    AISSAppendUInt32LE(data, dataSize);
    for (NSUInteger index = 0; index < sampleCount; index += 1) {
        int16_t sample = index < 480 ? 90 : (index % 2 == 0 ? 7000 : -7000);
        [data appendBytes:&sample length:sizeof(sample)];
    }
    NSURL *url = [NSURL fileURLWithPath:[
        NSTemporaryDirectory() stringByAppendingPathComponent:[
            NSString stringWithFormat:@"taption-offline-noise-%@.wav", NSUUID.UUID.UUIDString
        ]
    ]];
    NSError *error = nil;
    BOOL wrote = [data writeToURL:url options:NSDataWritingAtomic error:&error];
    XCTAssertTrue(wrote);
    XCTAssertNil(error);
    return url;
}

static NSData *AISSRead48kMonoPCMWithAVAssetReader(XCTestCase *testCase, NSURL *url) {
    AVURLAsset *asset = [AVURLAsset URLAssetWithURL:url options:nil];
    XCTestExpectation *trackExpectation = [testCase expectationWithDescription:@"load audio tracks"];
    __block NSArray<AVAssetTrack *> *tracks = nil;
    __block NSError *trackError = nil;
    [asset loadTracksWithMediaType:AVMediaTypeAudio completionHandler:^(NSArray<AVAssetTrack *> *loadedTracks, NSError *error) {
        tracks = loadedTracks;
        trackError = error;
        [trackExpectation fulfill];
    }];
    [testCase waitForExpectationsWithTimeout:5.0 handler:nil];
    XCTAssertNil(trackError);
    XCTAssertEqual(tracks.count, 1u);
    AVAssetTrack *track = tracks.firstObject;
    NSDictionary<NSString *, id> *settings = @{
        AVFormatIDKey: @(kAudioFormatLinearPCM),
        AVSampleRateKey: @48000,
        AVNumberOfChannelsKey: @1,
        AVLinearPCMBitDepthKey: @16,
        AVLinearPCMIsFloatKey: @NO,
        AVLinearPCMIsBigEndianKey: @NO,
        AVLinearPCMIsNonInterleaved: @NO
    };
    NSError *error = nil;
    AVAssetReader *reader = [[AVAssetReader alloc] initWithAsset:asset error:&error];
    XCTAssertNotNil(reader);
    XCTAssertNil(error);
    AVAssetReaderTrackOutput *output = [[AVAssetReaderTrackOutput alloc] initWithTrack:track outputSettings:settings];
    output.alwaysCopiesSampleData = NO;
    XCTAssertTrue([reader canAddOutput:output]);
    [reader addOutput:output];
    XCTAssertTrue([reader startReading]);

    NSMutableData *pcmData = [NSMutableData data];
    while (reader.status == AVAssetReaderStatusReading) {
        CMSampleBufferRef sampleBuffer = [output copyNextSampleBuffer];
        if (sampleBuffer == NULL) {
            break;
        }
        CMBlockBufferRef blockBuffer = CMSampleBufferGetDataBuffer(sampleBuffer);
        XCTAssertNotEqual(blockBuffer, NULL);
        size_t length = CMBlockBufferGetDataLength(blockBuffer);
        NSUInteger offset = pcmData.length;
        [pcmData increaseLengthBy:length];
        OSStatus status = CMBlockBufferCopyDataBytes(
            blockBuffer,
            0,
            length,
            ((uint8_t *)pcmData.mutableBytes) + offset
        );
        XCTAssertEqual(status, noErr);
        CFRelease(sampleBuffer);
    }
    XCTAssertEqual(reader.status, AVAssetReaderStatusCompleted);
    return pcmData;
}

static NSDictionary<NSString *, id> *AISSRNNoisePinnedModelManifest(void) {
    return @{
        @"schema": @"taption.rnnoise_model_artifact.v1",
        @"artifactName": @"rnnoise_data-0a8755f8e2d834eff6a54714ecc7d75f9932e845df35f8b59bc52a7cfe6e8b37.tar.gz",
        @"artifactVersion": @"0a8755f8e2d834eff6a54714ecc7d75f9932e845df35f8b59bc52a7cfe6e8b37",
        @"artifactChecksumSHA256": @"0a8755f8e2d834eff6a54714ecc7d75f9932e845df35f8b59bc52a7cfe6e8b37",
        @"artifactByteCount": @58603099,
        @"runtimeModelDownloadAllowed": @NO,
        @"licenseAccepted": @NO
    };
}

static NSString *AISSRNNoiseVersionDisplayString(NSDictionary<NSString *, id> *manifest) {
    NSString *version = [manifest[@"artifactVersion"] isKindOfClass:NSString.class]
        ? manifest[@"artifactVersion"]
        : @"unknown";
    NSNumber *byteCount = [manifest[@"artifactByteCount"] isKindOfClass:NSNumber.class]
        ? manifest[@"artifactByteCount"]
        : @0;
    BOOL checksumVerified = [manifest[@"artifactChecksumSHA256"] isEqual:version];
    return [NSString stringWithFormat:
        @"RNNoise model %@ - %@ bytes - checksum %@",
        version,
        byteCount,
        checksumVerified ? @"verified" : @"mismatch"
    ];
}

@implementation OfflineNoiseReductionPrototypeBridgeTests

- (void)testProcessesGenerated48kMonoFixtureWithoutDurationDrift {
    enum { sampleCount = 960 };
    int16_t input[sampleCount];
    int16_t output[sampleCount];
    for (size_t index = 0; index < sampleCount; index += 1) {
        if (index < 480) {
            input[index] = (index % 2 == 0) ? 120 : -120;
        } else {
            input[index] = (index % 2 == 0) ? 12000 : -9000;
        }
        output[index] = 32767;
    }

    AISSOfflineNoiseReductionPrototypeSummary summary;
    int status = AISSOfflineNoiseReductionPrototypeProcess48kMonoInt16(
        input,
        sampleCount,
        output,
        sampleCount,
        &summary
    );

    XCTAssertEqual(status, 0);
    XCTAssertEqual(summary.sampleRate, 48000);
    XCTAssertEqual(summary.frameSize, 480u);
    XCTAssertEqual(summary.inputSampleCount, sampleCount);
    XCTAssertEqual(summary.outputSampleCount, sampleCount);
    XCTAssertEqual(summary.processedFrameCount, 2u);
    XCTAssertEqual(summary.tailSampleCount, 0u);
    XCTAssertEqual(summary.lowEnergyMutedSampleCount, 480u);
    XCTAssertEqual(summary.clippedSampleCount, 0u);
    XCTAssertEqual(output[0], 0);
    XCTAssertEqual(output[479], 0);
    XCTAssertEqual(output[480], 12000);
    XCTAssertEqual(output[481], -9000);
}

- (void)testRejectsOutputBufferSmallerThanInput {
    int16_t input[4] = { 0, 1, 2, 3 };
    int16_t output[2] = { 0, 0 };
    AISSOfflineNoiseReductionPrototypeSummary summary;

    int status = AISSOfflineNoiseReductionPrototypeProcess48kMonoInt16(
        input,
        4,
        output,
        2,
        &summary
    );

    XCTAssertEqual(status, -2);
    XCTAssertEqual(summary.inputSampleCount, 4u);
    XCTAssertEqual(summary.outputSampleCount, 0u);
}

- (void)testRecordsTailSamplesForNonFullFrameInput {
    enum { sampleCount = 485 };
    int16_t input[sampleCount];
    int16_t output[sampleCount];
    for (size_t index = 0; index < sampleCount; index += 1) {
        input[index] = 700;
        output[index] = 0;
    }

    AISSOfflineNoiseReductionPrototypeSummary summary;
    int status = AISSOfflineNoiseReductionPrototypeProcess48kMonoInt16(
        input,
        sampleCount,
        output,
        sampleCount,
        &summary
    );

    XCTAssertEqual(status, 0);
    XCTAssertEqual(summary.processedFrameCount, 1u);
    XCTAssertEqual(summary.tailSampleCount, 5u);
    XCTAssertEqual(summary.outputSampleCount, sampleCount);
    XCTAssertEqual(output[0], 700);
    XCTAssertEqual(output[484], 700);
}

- (void)testAVAssetReaderFixtureFeedsOfflineWrapperAndCleansTemporaryPCM {
    NSURL *fixtureURL = AISSWrite48kMonoWAVFixture(self);
    NSData *pcmData = AISSRead48kMonoPCMWithAVAssetReader(self, fixtureURL);
    XCTAssertEqual(pcmData.length, 1440u * sizeof(int16_t));

    NSMutableData *processedData = [NSMutableData dataWithLength:pcmData.length];
    AISSOfflineNoiseReductionPrototypeSummary summary;
    int status = AISSOfflineNoiseReductionPrototypeProcess48kMonoInt16(
        (const int16_t *)pcmData.bytes,
        pcmData.length / sizeof(int16_t),
        (int16_t *)processedData.mutableBytes,
        processedData.length / sizeof(int16_t),
        &summary
    );
    XCTAssertEqual(status, 0);
    XCTAssertEqual(summary.inputSampleCount, 1440u);
    XCTAssertEqual(summary.outputSampleCount, 1440u);
    XCTAssertEqual(summary.processedFrameCount, 3u);
    XCTAssertEqual(summary.tailSampleCount, 0u);
    XCTAssertEqual(summary.lowEnergyMutedSampleCount, 480u);

    NSURL *processedURL = [NSURL fileURLWithPath:[
        NSTemporaryDirectory() stringByAppendingPathComponent:[
            NSString stringWithFormat:@"taption-offline-noise-%@.pcm", NSUUID.UUID.UUIDString
        ]
    ]];
    NSError *writeError = nil;
    XCTAssertTrue([processedData writeToURL:processedURL options:NSDataWritingAtomic error:&writeError]);
    XCTAssertNil(writeError);
    XCTAssertTrue([[NSFileManager defaultManager] fileExistsAtPath:processedURL.path]);

    NSURL *manifestURL = [processedURL URLByAppendingPathExtension:@"json"];
    NSDictionary<NSString *, id> *manifest = @{
        @"schema": @"taption.offline_noise_reduction_cache.v1",
        @"processor": @"offline_noise_reduction_prototype",
        @"sampleRate": @48000,
        @"channelCount": @1,
        @"encoding": @"pcm_s16le",
        @"inputSampleCount": @(summary.inputSampleCount),
        @"outputSampleCount": @(summary.outputSampleCount),
        @"durationSeconds": @((double)summary.outputSampleCount / 48000.0),
        @"processedFrameCount": @(summary.processedFrameCount),
        @"tailSampleCount": @(summary.tailSampleCount),
        @"byteCount": @(processedData.length)
    };
    NSError *manifestError = nil;
    NSData *manifestData = [NSJSONSerialization dataWithJSONObject:manifest options:NSJSONWritingSortedKeys error:&manifestError];
    XCTAssertNil(manifestError);
    XCTAssertTrue([manifestData writeToURL:manifestURL options:NSDataWritingAtomic error:&manifestError]);
    XCTAssertNil(manifestError);
    XCTAssertTrue([[NSFileManager defaultManager] fileExistsAtPath:manifestURL.path]);

    NSData *loadedManifestData = [NSData dataWithContentsOfURL:manifestURL];
    NSDictionary<NSString *, id> *loadedManifest = [NSJSONSerialization JSONObjectWithData:loadedManifestData options:0 error:&manifestError];
    XCTAssertNil(manifestError);
    XCTAssertEqualObjects(loadedManifest[@"schema"], @"taption.offline_noise_reduction_cache.v1");
    XCTAssertEqualObjects(loadedManifest[@"sampleRate"], @48000);
    XCTAssertEqualObjects(loadedManifest[@"channelCount"], @1);
    XCTAssertEqualObjects(loadedManifest[@"encoding"], @"pcm_s16le");
    XCTAssertEqualObjects(loadedManifest[@"inputSampleCount"], loadedManifest[@"outputSampleCount"]);
    XCTAssertEqualObjects(loadedManifest[@"byteCount"], @(processedData.length));

    NSError *removeProcessedError = nil;
    XCTAssertTrue([[NSFileManager defaultManager] removeItemAtURL:processedURL error:&removeProcessedError]);
    XCTAssertNil(removeProcessedError);
    XCTAssertFalse([[NSFileManager defaultManager] fileExistsAtPath:processedURL.path]);

    NSError *removeManifestError = nil;
    XCTAssertTrue([[NSFileManager defaultManager] removeItemAtURL:manifestURL error:&removeManifestError]);
    XCTAssertNil(removeManifestError);
    XCTAssertFalse([[NSFileManager defaultManager] fileExistsAtPath:manifestURL.path]);

    NSError *removeFixtureError = nil;
    XCTAssertTrue([[NSFileManager defaultManager] removeItemAtURL:fixtureURL error:&removeFixtureError]);
    XCTAssertNil(removeFixtureError);
    XCTAssertFalse([[NSFileManager defaultManager] fileExistsAtPath:fixtureURL.path]);
}

- (void)testHiddenRNNoiseModelManifestProvidesVersionDisplayMetadata {
    NSDictionary<NSString *, id> *manifest = AISSRNNoisePinnedModelManifest();
    NSString *display = AISSRNNoiseVersionDisplayString(manifest);

    XCTAssertEqualObjects(manifest[@"schema"], @"taption.rnnoise_model_artifact.v1");
    XCTAssertEqualObjects(manifest[@"artifactName"], @"rnnoise_data-0a8755f8e2d834eff6a54714ecc7d75f9932e845df35f8b59bc52a7cfe6e8b37.tar.gz");
    XCTAssertEqualObjects(manifest[@"artifactVersion"], manifest[@"artifactChecksumSHA256"]);
    XCTAssertEqualObjects(manifest[@"artifactByteCount"], @58603099);
    XCTAssertEqualObjects(manifest[@"runtimeModelDownloadAllowed"], @NO);
    XCTAssertEqualObjects(manifest[@"licenseAccepted"], @NO);
    XCTAssertTrue([display containsString:@"RNNoise model 0a8755f8e2d834eff6a54714ecc7d75f9932e845df35f8b59bc52a7cfe6e8b37"]);
    XCTAssertTrue([display containsString:@"58603099 bytes"]);
    XCTAssertTrue([display containsString:@"checksum verified"]);
}

- (void)testHiddenRNNoiseModelDeleteScopeLeavesWhisperAndSharedCacheUntouched {
    NSFileManager *fileManager = NSFileManager.defaultManager;
    NSURL *rootURL = [NSURL fileURLWithPath:[
        NSTemporaryDirectory() stringByAppendingPathComponent:[
            NSString stringWithFormat:@"taption-rnnoise-lifecycle-%@", NSUUID.UUID.UUIDString
        ]
    ]];
    NSURL *rnnoiseModelURL = [rootURL URLByAppendingPathComponent:@"RNNoise/Models/current" isDirectory:YES];
    NSURL *whisperModelURL = [rootURL URLByAppendingPathComponent:@"WhisperModels/Menu/models/openai_whisper-small" isDirectory:YES];
    NSURL *sharedClipCacheURL = [rootURL URLByAppendingPathComponent:@"SharedClipAudioCache" isDirectory:YES];
    XCTAssertTrue([fileManager createDirectoryAtURL:rnnoiseModelURL withIntermediateDirectories:YES attributes:nil error:nil]);
    XCTAssertTrue([fileManager createDirectoryAtURL:whisperModelURL withIntermediateDirectories:YES attributes:nil error:nil]);
    XCTAssertTrue([fileManager createDirectoryAtURL:sharedClipCacheURL withIntermediateDirectories:YES attributes:nil error:nil]);

    NSURL *rnnoiseArtifactURL = [rnnoiseModelURL URLByAppendingPathComponent:@"rnnoise_data.tar.gz"];
    NSURL *rnnoiseManifestURL = [rnnoiseModelURL URLByAppendingPathComponent:@"manifest.json"];
    NSURL *whisperMarkerURL = [whisperModelURL URLByAppendingPathComponent:@"keep-whisper.marker"];
    NSURL *clipMarkerURL = [sharedClipCacheURL URLByAppendingPathComponent:@"keep-clip-cache.pcm"];
    XCTAssertTrue([[@"rnnoise" dataUsingEncoding:NSUTF8StringEncoding] writeToURL:rnnoiseArtifactURL atomically:YES]);
    NSData *manifestData = [NSJSONSerialization dataWithJSONObject:AISSRNNoisePinnedModelManifest() options:NSJSONWritingSortedKeys error:nil];
    XCTAssertTrue([manifestData writeToURL:rnnoiseManifestURL atomically:YES]);
    XCTAssertTrue([[@"whisper" dataUsingEncoding:NSUTF8StringEncoding] writeToURL:whisperMarkerURL atomically:YES]);
    XCTAssertTrue([[@"clip" dataUsingEncoding:NSUTF8StringEncoding] writeToURL:clipMarkerURL atomically:YES]);

    XCTAssertTrue([fileManager removeItemAtURL:rnnoiseModelURL error:nil]);

    XCTAssertFalse([fileManager fileExistsAtPath:rnnoiseArtifactURL.path]);
    XCTAssertFalse([fileManager fileExistsAtPath:rnnoiseManifestURL.path]);
    XCTAssertTrue([fileManager fileExistsAtPath:whisperMarkerURL.path]);
    XCTAssertTrue([fileManager fileExistsAtPath:clipMarkerURL.path]);

    XCTAssertTrue([fileManager removeItemAtURL:rootURL error:nil]);
    XCTAssertFalse([fileManager fileExistsAtPath:rootURL.path]);
}

@end
