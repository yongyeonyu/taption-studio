import CoreGraphics
import Testing
@testable import TaptionVideoOutputKit

struct VideoOutputPolicyTests {
    @Test func overlayUsesHalfOpenFramesAndStableZOrder() {
        let back = ExportOverlayLayerDescriptor(
            stableID: "back",
            payloadKind: .sticker,
            components: [],
            startFrame: 3,
            endFrameExclusive: 8,
            canvasFrame: CGRect(x: 0, y: 0, width: 100, height: 100),
            zIndex: 10,
            contentSignature: "b"
        )
        let front = ExportOverlayLayerDescriptor(
            stableID: "front",
            payloadKind: .subtitle,
            components: [.subtitleText, .subtitleText, .subtitleBackground],
            startFrame: 3,
            endFrameExclusive: 8,
            canvasFrame: CGRect(x: 10, y: 20, width: 80, height: 30),
            zIndex: 100,
            contentSignature: "f"
        )
        let plan = ExportOverlayCompositionPlan(
            canvasWidth: 1_920,
            canvasHeight: 1_080,
            fps: 29.97,
            layers: [front, back]
        )

        #expect(plan.activeLayers(at: 2).isEmpty)
        #expect(plan.activeLayers(at: 3).map(\.stableID) == ["back", "front"])
        #expect(plan.activeLayers(at: 8).isEmpty)
        #expect(front.components == [.subtitleBackground, .subtitleText])
    }

    @Test func appendPlanLocksDurationWithoutPerFrameBuffers() {
        let plan = SubtitleVideoExportFrameAppendPlan.plan(
            totalFrames: 100,
            cues: [
                .init(startFrame: 0, endFrameExclusive: 10, renderSignature: "a"),
                .init(startFrame: 20, endFrameExclusive: 30, renderSignature: "b")
            ]
        )

        #expect(plan.appendPoints.map(\.frame) == [0, 10, 20, 30])
        #expect(plan.finalLockFrame == 99)
        #expect(plan.totalAppends == 5)
    }

    @Test func hevcPolicyPreservesHdrProfileAndBounds() {
        let parameters = HEVCExportBitratePolicy.parameters(
            width: 3_840,
            height: 2_160,
            fps: 30,
            tier: .high,
            isHDR: true,
            hdrIsHLG: true
        )

        #expect(parameters.profile == .main10)
        #expect(parameters.colorSpace == .bt2020HLG)
        #expect(parameters.averageBitRateBitsPerSecond == 24_900_000)
        #expect(parameters.usesHVC1)
    }

    @Test func hardwarePipelineRemainsBoundedAndDeterministic() {
        #expect(HardwareVideoPipelinePolicy.maximumQueuedFrameCount == 6)
        #expect(HardwareVideoPipelinePolicy.maximumWriterIdleSpins() == 600_000)
        #expect(HardwareVideoPipelinePolicy.finalOutputPerformanceMode == .fastHardware)
        #expect(HardwareVideoPipelinePolicy.transparentAlphaPerformanceMode == .qualityPreserving)
    }

    @Test func hardwareDiagnosticsSnapshotCarriesEveryAlphaDecision() {
        let diagnostics = HardwareVideoEncoderDiagnostics(
            codec: 0x68_76_63_41,
            width: 3_840,
            height: 2_160,
            frameRate: 59.94,
            sessionCreateStatus: 0,
            supportedPropertyQueryStatus: 0,
            preserveAlphaPropertySupported: false,
            preserveAlphaPropertyStatus: -12_900,
            alphaModePropertySupported: true,
            alphaModePropertyStatus: 0,
            prepareStatus: 0,
            hardwareReadbackStatus: 0,
            usingHardware: true,
            encoderIDReadbackStatus: 0,
            encoderID: "com.apple.videotoolbox.videoencoder.ave.hevc"
        )

        #expect(diagnostics.codecFourCC == "hvcA")
        #expect(diagnostics.width == 3_840)
        #expect(diagnostics.height == 2_160)
        #expect(diagnostics.frameRate == 59.94)
        #expect(diagnostics.preserveAlphaPropertySupported == false)
        #expect(diagnostics.preserveAlphaPropertyStatus == -12_900)
        #expect(diagnostics.alphaModePropertySupported == true)
        #expect(diagnostics.alphaModePropertyStatus == 0)
        #expect(diagnostics.usingHardware == true)

        let failure = HardwareVideoEncoderError.failed(
            "measured failure",
            diagnostics: diagnostics
        )
        #expect(failure.diagnostics == diagnostics)
        #expect(HardwareVideoEncoderError.cancelled.diagnostics == nil)
    }

    @Test func sessionPropertyProbeKeepsOptionalAlphaFailureAndRequiredModeFailClosed() {
        let queryFailure = HardwareVideoEncoderSessionProbe.supportedProperties(
            queryStatus: -12_900,
            preserveAlphaPresent: true,
            alphaModePresent: true
        )
        #expect(queryFailure.preserveAlpha == nil)
        #expect(queryFailure.alphaMode == nil)

        let propertyAbsence = HardwareVideoEncoderSessionProbe.supportedProperties(
            queryStatus: 0,
            preserveAlphaPresent: false,
            alphaModePresent: false
        )
        #expect(propertyAbsence.preserveAlpha == false)
        #expect(propertyAbsence.alphaMode == false)

        #expect(
            HardwareVideoEncoderSessionProbe.alphaModeFailureReason(
                preservesAlpha: true,
                input: alphaProbeInput(alphaModePropertyStatus: 0)
            ) == nil
        )
        #expect(
            HardwareVideoEncoderSessionProbe.alphaModeFailureReason(
                preservesAlpha: true,
                input: alphaProbeInput(alphaModePropertyStatus: -12_900)
            ) == "required hardware encoder alpha-mode property failed (-12900)"
        )
        #expect(
            HardwareVideoEncoderSessionProbe.alphaModeFailureReason(
                preservesAlpha: false,
                input: alphaProbeInput(
                    supportedPropertyQueryStatus: -12_900,
                    supportedPropertyDictionaryPresent: false,
                    alphaModePropertySupported: nil,
                    alphaModePropertyStatus: -12_900
                )
            ) == nil
        )
    }

    @Test func sessionPropertyProbeFailsClosedForSupportedPropertyQueryFailure() {
        #expect(
            HardwareVideoEncoderSessionProbe.alphaModeFailureReason(
                preservesAlpha: true,
                input: alphaProbeInput(
                    supportedPropertyQueryStatus: -12_900,
                    supportedPropertyDictionaryPresent: false,
                    preserveAlphaPropertySupported: nil,
                    alphaModePropertySupported: nil,
                    preserveAlphaPropertyStatus: nil,
                    alphaModePropertyStatus: nil
                )
            ) == "required hardware encoder supported-property query failed (-12900)"
        )
    }

    @Test func sessionPropertyProbeFailsClosedForMissingSupportedPropertyDictionary() {
        #expect(
            HardwareVideoEncoderSessionProbe.alphaModeFailureReason(
                preservesAlpha: true,
                input: alphaProbeInput(
                    supportedPropertyDictionaryPresent: false,
                    preserveAlphaPropertySupported: false,
                    alphaModePropertySupported: false,
                    preserveAlphaPropertyStatus: nil,
                    alphaModePropertyStatus: nil
                )
            ) == "required hardware encoder supported-property dictionary was unavailable"
        )
    }

    @Test func sessionPropertyProbeFailsClosedForAbsentRequiredAlphaModeEvenWhenSetterSucceeds() {
        #expect(
            HardwareVideoEncoderSessionProbe.alphaModeFailureReason(
                preservesAlpha: true,
                input: alphaProbeInput(
                    alphaModePropertySupported: false,
                    alphaModePropertyStatus: 0
                )
            ) == "required hardware encoder alpha-mode property is unsupported"
        )
    }

    @Test func preserveAlphaSetterFailureRemainsOptionalWhenRequiredAlphaModeIsSupported() {
        #expect(
            HardwareVideoEncoderSessionProbe.alphaModeFailureReason(
                preservesAlpha: true,
                input: alphaProbeInput(
                    preserveAlphaPropertyStatus: -12_900,
                    alphaModePropertyStatus: 0
                )
            ) == nil
        )
    }

    @Test func sessionPropertyProbeFailsClosedWhenRequiredAlphaModeStatusIsUnavailable() {
        #expect(
            HardwareVideoEncoderSessionProbe.alphaModeFailureReason(
                preservesAlpha: true,
                input: alphaProbeInput(alphaModePropertyStatus: nil)
            ) == "required hardware encoder alpha-mode property status unavailable"
        )
    }

    @Test func injectedSessionConfigurationOwnsTheActualAlphaCallOrderAndFailureBoundary() {
        var calls: [String] = []
        let configured = HardwareVideoEncoderSessionProbe.configureAlphaProperties(
            preservesAlpha: true,
            querySupportedProperties: {
                calls.append("query")
                return (0, true, true, true)
            },
            setPreserveAlpha: {
                calls.append("preserve")
                return -12_900
            },
            setAlphaMode: {
                calls.append("alpha-mode")
                return 0
            }
        )

        #expect(calls == ["query", "preserve", "alpha-mode"])
        #expect(configured.input.preserveAlphaPropertyStatus == -12_900)
        #expect(configured.input.alphaModePropertyStatus == 0)
        #expect(configured.failureReason == nil)

        calls.removeAll()
        let rejected = HardwareVideoEncoderSessionProbe.configureAlphaProperties(
            preservesAlpha: true,
            querySupportedProperties: {
                calls.append("query")
                return (-12_900, false, false, false)
            },
            setPreserveAlpha: {
                calls.append("preserve")
                return 0
            },
            setAlphaMode: {
                calls.append("alpha-mode")
                return 0
            }
        )

        #expect(calls == ["query"])
        #expect(
            rejected.failureReason
                == "required hardware encoder supported-property query failed (-12900)"
        )
    }

    @Test func hardwareReadbackRequiresSuccessfulTrueBooleanAndKeepsEncoderIDEvidence() {
        #expect(
            HardwareVideoEncoderSessionProbe.usingHardware(
                readbackStatus: 0,
                value: .boolean(true)
            )
        )
        #expect(
            !HardwareVideoEncoderSessionProbe.usingHardware(
                readbackStatus: 0,
                value: .boolean(false)
            )
        )
        #expect(
            !HardwareVideoEncoderSessionProbe.usingHardware(
                readbackStatus: -12_900,
                value: .boolean(true)
            )
        )
        #expect(
            !HardwareVideoEncoderSessionProbe.usingHardware(
                readbackStatus: 0,
                value: .missing
            )
        )
        #expect(
            !HardwareVideoEncoderSessionProbe.usingHardware(
                readbackStatus: 0,
                value: .other
            )
        )
        #expect(
            HardwareVideoEncoderSessionProbe.encoderID(
                readbackStatus: 0,
                value: .string("com.apple.videotoolbox.videoencoder.ave.hevc")
            ) == "com.apple.videotoolbox.videoencoder.ave.hevc"
        )
        #expect(
            HardwareVideoEncoderSessionProbe.encoderID(
                readbackStatus: 0,
                value: .missing
            ) == nil
        )
        #expect(
            HardwareVideoEncoderSessionProbe.encoderID(
                readbackStatus: -12_900,
                value: .string("com.apple.videotoolbox.videoencoder.ave.hevc")
            ) == nil
        )
    }

    private func alphaProbeInput(
        supportedPropertyQueryStatus: Int32 = 0,
        supportedPropertyDictionaryPresent: Bool = true,
        preserveAlphaPropertySupported: Bool? = true,
        alphaModePropertySupported: Bool? = true,
        preserveAlphaPropertyStatus: Int32? = 0,
        alphaModePropertyStatus: Int32? = 0
    ) -> HardwareVideoEncoderSessionProbeInput {
        HardwareVideoEncoderSessionProbeInput(
            supportedPropertyQueryStatus: supportedPropertyQueryStatus,
            supportedPropertyDictionaryPresent: supportedPropertyDictionaryPresent,
            preserveAlphaPropertySupported: preserveAlphaPropertySupported,
            alphaModePropertySupported: alphaModePropertySupported,
            preserveAlphaPropertyStatus: preserveAlphaPropertyStatus,
            alphaModePropertyStatus: alphaModePropertyStatus
        )
    }
}
