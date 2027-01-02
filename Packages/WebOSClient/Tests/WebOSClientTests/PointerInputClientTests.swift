// Copyright (c) 2026 RemoteiOS Contributors
// SPDX-License-Identifier: MIT

import Foundation
import Testing
@testable import WebOSClient

@Suite("PointerInputClient")
struct PointerInputClientTests {
    private let defaultHost = "192.168.1.42"
    private let defaultPath = "wss://192.168.1.42:3001/resources/pointer"
    private let rateTolerance = 1e-12

    // MARK: - Configuration

    @Test func configurationClampsUpdateRateAndDerivesInterval() {
        let defaultConfig = PointerInputConfiguration()
        #expect(defaultConfig.updateRateHz == 60)
        #expect(abs(defaultConfig.moveIntervalSeconds - 1.0 / 60.0) < rateTolerance)

        let high = PointerInputConfiguration(updateRateHz: 120)
        #expect(high.updateRateHz == 60)
        #expect(abs(high.moveIntervalSeconds - 1.0 / 60.0) < rateTolerance)

        let low = PointerInputConfiguration(updateRateHz: 10)
        #expect(low.updateRateHz == 30)
        #expect(abs(low.moveIntervalSeconds - 1.0 / 30.0) < rateTolerance)

        let mid = PointerInputConfiguration(updateRateHz: 45)
        #expect(mid.updateRateHz == 45)
        #expect(abs(mid.moveIntervalSeconds - 1.0 / 45.0) < rateTolerance)

        for nonFinite in [Double.nan, Double.infinity, -Double.infinity] {
            let config = PointerInputConfiguration(updateRateHz: nonFinite)
            #expect(config.updateRateHz == 60)
            #expect(abs(config.moveIntervalSeconds - 1.0 / 60.0) < rateTolerance)
        }
    }

    @Test func configurationSetterClampsAndSanitizesInput() {
        var config = PointerInputConfiguration(updateRateHz: 60)

        config.updateRateHz = 999
        #expect(config.updateRateHz == 60)
        #expect(abs(config.moveIntervalSeconds - 1.0 / 60.0) < rateTolerance)

        config.updateRateHz = -5
        #expect(config.updateRateHz == 30)
        #expect(abs(config.moveIntervalSeconds - 1.0 / 30.0) < rateTolerance)

        config.updateRateHz = 48
        #expect(config.updateRateHz == 48)
        #expect(abs(config.moveIntervalSeconds - 1.0 / 48.0) < rateTolerance)

        config.updateRateHz = .nan
        #expect(config.updateRateHz == 60)
        #expect(abs(config.moveIntervalSeconds - 1.0 / 60.0) < rateTolerance)

        config.updateRateHz = .infinity
        #expect(config.updateRateHz == 60)
    }

    @Test func configurationSanitizesIdlePingAndTimeout() {
        let defaults = PointerInputConfiguration()
        #expect(defaults.idlePingIntervalSeconds == 10)
        #expect(defaults.pingTimeoutSeconds == 5)

        let custom = PointerInputConfiguration(
            updateRateHz: 45,
            idlePingIntervalSeconds: 1.25,
            pingTimeoutSeconds: 0.5
        )
        #expect(custom.updateRateHz == 45)
        #expect(custom.idlePingIntervalSeconds == 1.25)
        #expect(custom.pingTimeoutSeconds == 0.5)
        #expect(custom == PointerInputConfiguration(
            updateRateHz: 45,
            idlePingIntervalSeconds: 1.25,
            pingTimeoutSeconds: 0.5
        ))
        #expect(custom != PointerInputConfiguration())

        for invalid in [0.0, -1.0, Double.nan, Double.infinity, -Double.infinity] {
            let sanitized = PointerInputConfiguration(
                updateRateHz: 60,
                idlePingIntervalSeconds: invalid,
                pingTimeoutSeconds: invalid
            )
            #expect(sanitized.idlePingIntervalSeconds == 10)
            #expect(sanitized.pingTimeoutSeconds == 5)
        }

        var mutable = PointerInputConfiguration()
        mutable.idlePingIntervalSeconds = 0
        #expect(mutable.idlePingIntervalSeconds == 10)
        mutable.idlePingIntervalSeconds = .nan
        #expect(mutable.idlePingIntervalSeconds == 10)
        mutable.idlePingIntervalSeconds = 3
        #expect(mutable.idlePingIntervalSeconds == 3)
        mutable.pingTimeoutSeconds = -2
        #expect(mutable.pingTimeoutSeconds == 5)
        mutable.pingTimeoutSeconds = .infinity
        #expect(mutable.pingTimeoutSeconds == 5)
        mutable.pingTimeoutSeconds = 2.5
        #expect(mutable.pingTimeoutSeconds == 2.5)
    }

    @Test func sleeperReceivesConfiguredMoveInterval() async throws {
        let provider = PointerFakeProvider()
        let transport = PointerFakeTransport()
        let sleeper = PointerManualSleeper()
        let configuration = PointerInputConfiguration(updateRateHz: 10) // Clamps to 30 Hz.
        let client = PointerInputClient(
            provider: provider,
            transport: transport,
            sleeper: sleeper,
            configuration: configuration,
            heartbeatSleeper: PointerManualSleeper()
        )

        await client.move(dx: 1, dy: 0, down: true)
        #expect(await pollUntil { sleeper.recordedCount == 1 })
        #expect(abs(sleeper.durations[0] - configuration.moveIntervalSeconds) < rateTolerance)
        #expect(abs(sleeper.durations[0] - 1.0 / 30.0) < rateTolerance)
        #expect(sleeper.pendingCount == 1)

        #expect(sleeper.resolveNext())
        #expect(await pollUntil { transport.sentFrames.count == 1 })
        #expect(transport.sentFrames == [moveFrame(dx: 1, dy: 0, down: true)])
        await client.disconnect()
    }

    // MARK: - Coalescing

    @Test func moveDeltasCoalesceAccumulateAndSendAfterTick() async throws {
        let provider = PointerFakeProvider()
        let transport = PointerFakeTransport()
        let sleeper = PointerManualSleeper()
        let configuration = PointerInputConfiguration()
        let client = PointerInputClient(
            provider: provider,
            transport: transport,
            sleeper: sleeper,
            configuration: configuration,
            heartbeatSleeper: PointerManualSleeper()
        )

        await client.move(dx: 3, dy: -1, down: true)
        await client.move(dx: 4, dy: 5, down: true)
        await client.move(dx: -2, dy: 1, down: false)

        #expect(await pollUntil { sleeper.recordedCount == 1 })
        #expect(abs(sleeper.durations[0] - configuration.moveIntervalSeconds) < rateTolerance)
        await drainScheduler(yields: 100)

        // Nothing is sent and no connection is attempted before the timer tick.
        #expect(transport.sentFrames.isEmpty)
        #expect(provider.requestCount == 0)
        #expect(transport.connectAttempts.isEmpty)
        #expect(await client.isConnected == false)

        #expect(sleeper.resolveNext())
        #expect(await pollUntil { transport.sentFrames.count == 1 })
        #expect(transport.sentFrames == [moveFrame(dx: 5, dy: 5, down: false)])
        #expect(provider.requestCount == 1)
        #expect(transport.connectAttempts.count == 1)
        #expect(transport.connectedEndpoints.count == 1)
        #expect(transport.connectedEndpoints.first?.url.absoluteString == defaultPath)
        #expect(transport.connectedEndpoints.first?.allowedLocalHost == defaultHost)
        #expect(await client.isConnected)

        // A second batch yields a second frame without reconnecting.
        await client.move(dx: 1, dy: 2, down: true)
        #expect(await pollUntil { sleeper.recordedCount == 2 && sleeper.pendingCount == 1 })
        #expect(sleeper.resolveNext())
        #expect(await pollUntil { transport.sentFrames.count == 2 })
        #expect(transport.sentFrames == [
            moveFrame(dx: 5, dy: 5, down: false),
            moveFrame(dx: 1, dy: 2, down: true)
        ])
        #expect(provider.requestCount == 1)
        #expect(transport.connectAttempts.count == 1)
        await client.stop()
    }

    @Test func noOpMoveBatchSendsNothingWhileDownChangeSends() async throws {
        let provider = PointerFakeProvider()
        let transport = PointerFakeTransport()
        let sleeper = PointerManualSleeper()
        let client = PointerInputClient(
            provider: provider,
            transport: transport,
            sleeper: sleeper,
            heartbeatSleeper: PointerManualSleeper()
        )
        try await client.connect()

        // Zero deltas with unchanged initial `down == false` are a no-op.
        await client.move(dx: 0, dy: 0, down: false)
        #expect(await pollUntil { sleeper.recordedCount == 1 && sleeper.pendingCount == 1 })
        #expect(sleeper.resolveNext())
        try await client.click()
        #expect(transport.sentFrames == ["type:click\n\n"])
        #expect(sleeper.pendingCount == 0)

        // Zero deltas with a changed `down` state still send a move frame.
        await client.move(dx: 0, dy: 0, down: true)
        #expect(await pollUntil { sleeper.recordedCount == 2 && sleeper.pendingCount == 1 })
        #expect(sleeper.resolveNext())
        #expect(await pollUntil { transport.sentFrames.count == 2 })
        #expect(transport.sentFrames == [
            "type:click\n\n",
            moveFrame(dx: 0, dy: 0, down: true)
        ])

        // Another zero-delta frame with unchanged `down == true` is also a no-op.
        await client.move(dx: 0, dy: 0, down: true)
        #expect(await pollUntil { sleeper.recordedCount == 3 && sleeper.pendingCount == 1 })
        #expect(sleeper.resolveNext())
        try await client.click()
        #expect(transport.sentFrames == [
            "type:click\n\n",
            moveFrame(dx: 0, dy: 0, down: true),
            "type:click\n\n"
        ])
        await client.stop()
    }

    // MARK: - Ordering

    @Test func pendingMoveFlushesBeforeClickWithoutDuplicateLater() async throws {
        try await assertPendingMoveFlushesBeforeDiscrete(expectedDiscreteFrame: "type:click\n\n") { client in
            try await client.click()
        }
    }

    @Test func pendingMoveFlushesBeforeButtonForMappedCommand() async throws {
        try await assertPendingMoveFlushesBeforeDiscrete(expectedDiscreteFrame: "type:button\nname:ENTER\n\n") { client in
            try await client.button(for: .ok)
        }
    }

    @Test func pendingMoveFlushesBeforeScroll() async throws {
        try await assertPendingMoveFlushesBeforeDiscrete(expectedDiscreteFrame: "type:scroll\ndx:0\ndy:-3\n\n") { client in
            try await client.scroll(dx: 0, dy: -3)
        }
    }

    // MARK: - Invalid Input & Mapping

    @Test func invalidButtonNameThrowsWithoutSideEffects() async {
        let provider = PointerFakeProvider()
        let transport = PointerFakeTransport()
        let sleeper = PointerManualSleeper()
        let client = PointerInputClient(
            provider: provider,
            transport: transport,
            sleeper: sleeper,
            heartbeatSleeper: PointerManualSleeper()
        )
        await client.move(dx: 4, dy: 5, down: true)
        #expect(await pollUntil { sleeper.pendingCount == 1 })

        for invalidName in ["", "click", "ENTER HOME", String(repeating: "A", count: 65)] {
            do {
                try await client.button(name: invalidName)
                Issue.record("Expected malformedMessage for button name '\(invalidName)'")
            } catch let error as WebOSError {
                guard case .malformedMessage = error else {
                    Issue.record("Expected malformedMessage, got \(error)")
                    continue
                }
            } catch {
                Issue.record("Expected WebOSError, got \(error)")
            }
        }

        await drainScheduler(yields: 100)
        #expect(provider.requestCount == 0)
        #expect(transport.connectAttempts.isEmpty)
        #expect(transport.sentFrames.isEmpty)
        #expect(await client.isConnected == false)
        #expect(sleeper.pendingCount == 1)
        await client.disconnect()
        #expect(sleeper.pendingCount == 0)
    }

    @Test func nonPointerCommandThrowsPointerSocketUnavailableWithoutSideEffects() async {
        let provider = PointerFakeProvider()
        let transport = PointerFakeTransport()
        let sleeper = PointerManualSleeper()
        let client = PointerInputClient(
            provider: provider,
            transport: transport,
            sleeper: sleeper,
            heartbeatSleeper: PointerManualSleeper()
        )
        await client.move(dx: 1, dy: 2, down: false)
        #expect(await pollUntil { sleeper.pendingCount == 1 })

        await #expect(throws: WebOSError.pointerSocketUnavailable) {
            try await client.button(for: .volumeUp)
        }

        await drainScheduler(yields: 100)
        #expect(provider.requestCount == 0)
        #expect(transport.connectAttempts.isEmpty)
        #expect(transport.sentFrames.isEmpty)
        #expect(sleeper.pendingCount == 1)
        await client.disconnect()
    }

    @Test func validRemoteCommandsMapToPointerButtonFrames() async throws {
        let provider = PointerFakeProvider()
        let transport = PointerFakeTransport()
        let sleeper = PointerManualSleeper()
        let client = PointerInputClient(
            provider: provider,
            transport: transport,
            sleeper: sleeper,
            heartbeatSleeper: PointerManualSleeper()
        )
        try await client.connect()

        let mappings: [(RemoteCommand, String)] = [
            (.ok, "ENTER"),
            (.back, "BACK"),
            (.up, "UP"),
            (.captions, "CC"),
            (.digit(7), "7"),
            (.colorRed, "RED")
        ]
        for (command, _) in mappings {
            try await client.button(for: command)
        }

        #expect(transport.sentFrames == mappings.map { "type:button\nname:\($0.1)\n\n" })
        #expect(provider.requestCount == 1)
        await client.stop()
    }

    // MARK: - FIFO Serialization

    @Test func fifoSerializationUnderSuspendedSendPreservesCallOrder() async throws {
        let provider = PointerFakeProvider()
        let transport = PointerFakeTransport(suspendSends: true)
        let sleeper = PointerManualSleeper()
        let client = PointerInputClient(
            provider: provider,
            transport: transport,
            sleeper: sleeper,
            heartbeatSleeper: PointerManualSleeper()
        )
        defer { _ = transport.completeAllPendingSends() }

        try await client.connect()

        let firstClick = Task<Void, any Error> { try await client.click() }
        #expect(await pollUntil { transport.inFlightSendCount == 1 })
        #expect(transport.sentFrames == ["type:click\n\n"])
        #expect(transport.maxConcurrentSends == 1)

        await client.move(dx: 4, dy: 2, down: true)
        let secondClick = Task<Void, any Error> { try await client.click() }
        #expect(await waitForTimerFlush(sleeper: sleeper, expectedSleepCount: 1))
        #expect(transport.sentFrames == ["type:click\n\n"])

        await client.move(dx: -1, dy: 0, down: false)
        let scrollTask = Task<Void, any Error> { try await client.scroll(dx: 0, dy: -3) }
        #expect(await waitForTimerFlush(sleeper: sleeper, expectedSleepCount: 2))
        #expect(transport.sentFrames == ["type:click\n\n"])

        await client.move(dx: 2, dy: 0, down: true)
        let buttonTask = Task<Void, any Error> { try await client.button(for: .ok) }
        #expect(await waitForTimerFlush(sleeper: sleeper, expectedSleepCount: 3))

        let expectedFrames = [
            "type:click\n\n",
            moveFrame(dx: 4, dy: 2, down: true),
            "type:click\n\n",
            moveFrame(dx: -1, dy: 0, down: false),
            "type:scroll\ndx:0\ndy:-3\n\n",
            moveFrame(dx: 2, dy: 0, down: true),
            "type:button\nname:ENTER\n\n"
        ]
        #expect(transport.sentFrames == ["type:click\n\n"])
        #expect(transport.inFlightSendCount == 1)
        #expect(provider.requestCount == 1)

        for expectedCount in 2...expectedFrames.count {
            #expect(transport.completeNextSend())
            #expect(await pollUntil { transport.sentFrames.count == expectedCount })
            #expect(transport.sentFrames == Array(expectedFrames.prefix(expectedCount)))
            #expect(transport.inFlightSendCount == 1)
            #expect(transport.maxConcurrentSends == 1)
        }

        #expect(transport.completeNextSend())
        #expect(await pollUntil { transport.completedSendCount == expectedFrames.count })
        #expect(transport.inFlightSendCount == 0)
        #expect(transport.maxConcurrentSends == 1)
        #expect(transport.sentFrames == expectedFrames)

        await assertTaskSucceeds(firstClick)
        await assertTaskSucceeds(secondClick)
        await assertTaskSucceeds(scrollTask)
        await assertTaskSucceeds(buttonTask)
        await client.stop()
    }

    // MARK: - Shared Connection Attempts

    @Test func concurrentOperationsShareSingleProviderFetch() async throws {
        let provider = PointerFakeProvider(suspendSocketPathRequests: true)
        let transport = PointerFakeTransport()
        let sleeper = PointerManualSleeper()
        let client = PointerInputClient(
            provider: provider,
            transport: transport,
            sleeper: sleeper,
            heartbeatSleeper: PointerManualSleeper()
        )

        let first = Task<Void, any Error> { try await client.click() }
        #expect(await pollUntil { provider.pendingPathRequestCount == 1 })
        #expect(provider.requestCount == 1)

        let second = Task<Void, any Error> { try await client.click() }
        await drainScheduler(yields: 200)
        #expect(provider.requestCount == 1)
        #expect(provider.pendingPathRequestCount == 1)
        #expect(transport.connectAttempts.isEmpty)
        #expect(transport.sentFrames.isEmpty)
        #expect(await client.isConnected == false)

        #expect(provider.resolveNextPathRequest())
        #expect(await pollUntil { transport.sentFrames.count == 2 })
        #expect(provider.requestCount == 1)
        #expect(transport.connectAttempts.count == 1)
        #expect(transport.connectedEndpoints.count == 1)
        #expect(transport.connectedEndpoints.first?.url.absoluteString == defaultPath)
        #expect(transport.connectedEndpoints.first?.allowedLocalHost == defaultHost)
        #expect(transport.sentFrames == ["type:click\n\n", "type:click\n\n"])
        #expect(await client.isConnected)

        await assertTaskSucceeds(first)
        await assertTaskSucceeds(second)
        await client.stop()
    }

    @Test func concurrentOperationsShareSingleTransportConnect() async throws {
        let provider = PointerFakeProvider()
        let transport = PointerFakeTransport(suspendConnects: true)
        let sleeper = PointerManualSleeper()
        let client = PointerInputClient(
            provider: provider,
            transport: transport,
            sleeper: sleeper,
            heartbeatSleeper: PointerManualSleeper()
        )
        defer { _ = transport.completeAllPendingConnects() }

        let first = Task<Void, any Error> { try await client.click() }
        #expect(await pollUntil { transport.pendingConnectCount == 1 })
        #expect(provider.requestCount == 1)
        #expect(transport.connectAttempts.count == 1)

        let second = Task<Void, any Error> { try await client.click() }
        await drainScheduler(yields: 200)
        #expect(provider.requestCount == 1)
        #expect(transport.connectAttempts.count == 1)
        #expect(transport.pendingConnectCount == 1)
        #expect(transport.sentFrames.isEmpty)

        #expect(transport.completeNextConnect())
        #expect(await pollUntil { transport.sentFrames.count == 2 })
        #expect(provider.requestCount == 1)
        #expect(transport.connectAttempts.count == 1)
        #expect(transport.connectedEndpoints.count == 1)
        #expect(transport.sentFrames == ["type:click\n\n", "type:click\n\n"])
        #expect(await client.isConnected)

        await assertTaskSucceeds(first)
        await assertTaskSucceeds(second)
        await client.stop()
    }

    // MARK: - Reconnect & Lazy Connection

    @Test func reconnectInvalidatesAndAutoRefreshesPointerSocket() async throws {
        let pathA = "wss://192.168.1.42:3001/resources/pointer-a"
        let pathB = "wss://192.168.1.42:3001/resources/pointer-b"
        let provider = PointerFakeProvider(queuedPaths: [pathA, pathB])
        let transport = PointerFakeTransport()
        let sleeper = PointerManualSleeper()
        let client = PointerInputClient(
            provider: provider,
            transport: transport,
            sleeper: sleeper,
            heartbeatSleeper: PointerManualSleeper()
        )

        await client.startObservingConnection()
        #expect(await client.isObservingConnection)
        provider.yieldState(.connected)
        #expect(await pollUntil { provider.connectionStatesCallCount == 1 })
        await drainScheduler(yields: 100)

        try await client.click()
        #expect(provider.requestCount == 1)
        #expect(transport.connectedEndpoints.count == 1)
        #expect(transport.connectedEndpoints.first?.url.absoluteString == pathA)
        #expect(transport.connectedEndpoints.first?.allowedLocalHost == defaultHost)
        #expect(transport.sentFrames == ["type:click\n\n"])
        #expect(await client.isConnected)

        await client.move(dx: 7, dy: 8, down: true)
        #expect(await pollUntil { sleeper.pendingCount == 1 })
        let disconnectsBefore = transport.disconnectCount

        provider.yieldState(.reconnecting(attempt: 1, nextDelaySeconds: 0.5))
        #expect(await pollUntil {
            guard transport.disconnectCount >= disconnectsBefore + 1, sleeper.pendingCount == 0 else {
                return false
            }
            return await client.isConnected == false
        })
        #expect(transport.disconnectCount == disconnectsBefore + 1)
        await drainScheduler(yields: 200)

        // Pending move timer is cancelled and no frame is emitted after invalidation.
        #expect(transport.sentFrames == ["type:click\n\n"])
        #expect(sleeper.pendingCount == 0)
        #expect(provider.requestCount == 1)
        #expect(transport.connectedEndpoints.count == 1)

        provider.yieldState(.connected)
        #expect(await pollUntil {
            let connected = await client.isConnected
            guard connected else { return false }
            guard provider.requestCount == 2, transport.connectedEndpoints.count == 2 else { return false }
            return transport.connectedEndpoints.last?.url.absoluteString == pathB
        })
        #expect(transport.connectedEndpoints.last?.allowedLocalHost == defaultHost)
        #expect(transport.connectAttempts.count == 2)
        #expect(sleeper.pendingCount == 0)

        try await client.click()
        #expect(transport.sentFrames == ["type:click\n\n", "type:click\n\n"])
        #expect(provider.requestCount == 2)
        #expect(transport.connectAttempts.count == 2)
        #expect(await client.isConnected)

        await client.stop()
        provider.finishStates()
        #expect(await client.isObservingConnection == false)
        #expect(await client.isConnected == false)
    }

    @Test func connectedTransitionsDoNothingWhenClientNeverActive() async throws {
        let provider = PointerFakeProvider()
        let transport = PointerFakeTransport()
        let sleeper = PointerManualSleeper()
        let client = PointerInputClient(
            provider: provider,
            transport: transport,
            sleeper: sleeper,
            heartbeatSleeper: PointerManualSleeper()
        )

        await client.startObservingConnection()
        #expect(await client.isObservingConnection)
        provider.yieldState(.connected)
        #expect(await pollUntil { provider.connectionStatesCallCount == 1 })
        provider.yieldState(.disconnected)
        provider.yieldState(.connected)
        provider.finishStates()

        // Finishing the stream proves all replayed states were handled before ending observation.
        #expect(await pollUntil { await client.isObservingConnection == false })
        #expect(provider.requestCount == 0)
        #expect(transport.connectAttempts.isEmpty)
        #expect(transport.disconnectCount == 0)
        #expect(transport.sentFrames.isEmpty)
        #expect(await client.isConnected == false)

        try await client.click()
        #expect(provider.requestCount == 1)
        #expect(transport.connectAttempts.count == 1)
        #expect(transport.connectedEndpoints.count == 1)
        #expect(transport.connectedEndpoints.first?.url.absoluteString == defaultPath)
        #expect(transport.sentFrames == ["type:click\n\n"])
        #expect(await client.isConnected)
        await client.stop()
    }

    // MARK: - In-Flight Invalidation

    @Test func inFlightDiscreteWaiterFailsPromptlyOnInvalidation() async throws {
        let provider = PointerFakeProvider()
        let transport = PointerFakeTransport(suspendSends: true)
        let sleeper = PointerManualSleeper()
        let client = PointerInputClient(
            provider: provider,
            transport: transport,
            sleeper: sleeper,
            heartbeatSleeper: PointerManualSleeper()
        )
        defer { _ = transport.completeAllPendingSends() }

        await client.startObservingConnection()
        #expect(await pollUntil { provider.connectionStatesCallCount == 1 })
        provider.yieldState(.connected)
        await drainScheduler(yields: 100)

        let clickTask = Task<Void, any Error> { try await client.click() }
        #expect(await pollUntil { transport.inFlightSendCount == 1 })
        #expect(transport.sentFrames == ["type:click\n\n"])
        #expect(await client.isConnected)
        let disconnectsBefore = transport.disconnectCount

        provider.yieldState(.disconnected)

        let outcome = await awaitBounded(clickTask)
        switch outcome {
        case .completed(.failure(let error)):
            #expect(error as? WebOSError == .disconnected)
        case .completed(.success):
            Issue.record("Expected click to fail on invalidation")
        case .timedOut:
            Issue.record("click() hung instead of failing on invalidation")
        }
        #expect(await pollUntil { transport.disconnectCount >= disconnectsBefore + 1 })
        #expect(await pollUntil { await client.isConnected == false })

        // Release the suspended transport send so the writer task can finish cleanup.
        #expect(transport.completeNextSend())
        #expect(await pollUntil { transport.inFlightSendCount == 0 })
        await drainScheduler(yields: 100)

        #expect(transport.sentFrames == ["type:click\n\n"])
        #expect(provider.requestCount == 1)
        await client.stop()
        provider.finishStates()
    }

    // MARK: - Error Propagation & Retry

    @Test func transportConnectErrorPropagatesAndNextOperationRetries() async throws {
        let provider = PointerFakeProvider()
        let transport = PointerFakeTransport()
        let connectError = WebOSError.connectionFailed(underlying: "handshake failed")
        transport.enqueueConnectFailure(connectError)
        let sleeper = PointerManualSleeper()
        let client = PointerInputClient(
            provider: provider,
            transport: transport,
            sleeper: sleeper,
            heartbeatSleeper: PointerManualSleeper()
        )

        await #expect(throws: connectError) {
            try await client.click()
        }
        #expect(provider.requestCount == 1)
        #expect(transport.connectAttempts.count == 1)
        #expect(transport.connectedEndpoints.isEmpty)
        #expect(transport.sentFrames.isEmpty)
        #expect(await client.isConnected == false)

        try await client.click()
        #expect(provider.requestCount == 2)
        #expect(transport.connectAttempts.count == 2)
        #expect(transport.connectedEndpoints.count == 1)
        #expect(transport.sentFrames == ["type:click\n\n"])
        #expect(await client.isConnected)
        await client.stop()
    }

    @Test func providerErrorPropagatesUnchangedAndNextOperationRetries() async throws {
        let provider = PointerFakeProvider()
        let providerError = WebOSError.tvError(code: 500, message: "pointer denied")
        provider.enqueueSocketPathError(providerError)
        let transport = PointerFakeTransport()
        let sleeper = PointerManualSleeper()
        let client = PointerInputClient(
            provider: provider,
            transport: transport,
            sleeper: sleeper,
            heartbeatSleeper: PointerManualSleeper()
        )

        await #expect(throws: providerError) {
            try await client.click()
        }
        #expect(provider.requestCount == 1)
        #expect(transport.connectAttempts.isEmpty)
        #expect(transport.sentFrames.isEmpty)
        #expect(await client.isConnected == false)

        try await client.click()
        #expect(provider.requestCount == 2)
        #expect(transport.connectAttempts.count == 1)
        #expect(transport.connectedEndpoints.count == 1)
        #expect(transport.sentFrames == ["type:click\n\n"])
        #expect(await client.isConnected)
        await client.stop()
    }

    @Test func suspiciousWebOSErrorsPropagateUnchangedFromConnectAndSend() async throws {
        for expected in [
            WebOSError.tlsValidationFailed(reason: "pin mismatch"),
            WebOSError.pointerSocketUnavailable,
            WebOSError.malformedMessage("unexpected frame"),
            WebOSError.tvError(code: 403, message: "denied")
        ] {
            let provider = PointerFakeProvider()
            let transport = PointerFakeTransport()
            transport.enqueueConnectFailure(expected)
            let sleeper = PointerManualSleeper()
            let client = PointerInputClient(
                provider: provider,
                transport: transport,
                sleeper: sleeper,
                heartbeatSleeper: PointerManualSleeper()
            )

            await #expect(throws: expected) {
                try await client.click()
            }
            #expect(transport.sentFrames.isEmpty)
            #expect(transport.connectedEndpoints.isEmpty)
            #expect(await client.isConnected == false)
            await client.disconnect()
        }

        // A transport send failure propagates unchanged, invalidates the socket, and retries fresh.
        let provider = PointerFakeProvider()
        let transport = PointerFakeTransport()
        let sendError = WebOSError.tvError(code: 503, message: "busy")
        transport.enqueueSendFailure(sendError)
        let sleeper = PointerManualSleeper()
        let client = PointerInputClient(
            provider: provider,
            transport: transport,
            sleeper: sleeper,
            heartbeatSleeper: PointerManualSleeper()
        )

        await #expect(throws: sendError) {
            try await client.click()
        }
        #expect(transport.sentFrames == ["type:click\n\n"])
        #expect(await pollUntil { transport.disconnectCount >= 1 })
        #expect(await client.isConnected == false)

        try await client.click()
        #expect(provider.requestCount == 2)
        #expect(transport.connectAttempts.count == 2)
        #expect(transport.connectedEndpoints.count == 2)
        #expect(transport.sentFrames == ["type:click\n\n", "type:click\n\n"])
        #expect(await client.isConnected)
        await client.stop()
    }

    // MARK: - disconnect() vs stop()

    @Test func disconnectKeepsObservationWithoutAutoRefreshUntilNextOperation() async throws {
        let pathA = "wss://192.168.1.42:3001/resources/pointer-a"
        let pathB = "wss://192.168.1.42:3001/resources/pointer-b"
        let pathC = "wss://192.168.1.42:3001/resources/pointer-c"
        let provider = PointerFakeProvider(queuedPaths: [pathA, pathB, pathC])
        let transport = PointerFakeTransport()
        let sleeper = PointerManualSleeper()
        let client = PointerInputClient(
            provider: provider,
            transport: transport,
            sleeper: sleeper,
            heartbeatSleeper: PointerManualSleeper()
        )

        await client.startObservingConnection()
        #expect(await pollUntil { provider.connectionStatesCallCount == 1 })
        provider.yieldState(.connected)
        await drainScheduler(yields: 100)

        try await client.click()
        #expect(provider.requestCount == 1)
        #expect(transport.connectedEndpoints.first?.url.absoluteString == pathA)
        #expect(await client.isConnected)

        let disconnectsBefore = transport.disconnectCount
        await client.disconnect()
        #expect(await client.isConnected == false)
        #expect(await client.isObservingConnection)
        #expect(transport.disconnectCount == disconnectsBefore + 1)
        #expect(provider.requestCount == 1)

        // Primary transitions after a manual disconnect must not auto-refresh.
        provider.yieldState(.disconnected)
        await drainScheduler(yields: 150)
        provider.yieldState(.connected)
        await drainScheduler(yields: 250)
        #expect(provider.requestCount == 1)
        #expect(transport.connectAttempts.count == 1)
        #expect(transport.disconnectCount == disconnectsBefore + 1)
        #expect(await client.isConnected == false)
        #expect(await client.isObservingConnection)

        // A later operation reactivates lazy connecting with a fresh path.
        try await client.click()
        #expect(provider.requestCount == 2)
        #expect(transport.connectAttempts.count == 2)
        #expect(transport.connectedEndpoints.last?.url.absoluteString == pathB)
        #expect(transport.sentFrames == ["type:click\n\n", "type:click\n\n"])
        #expect(await client.isConnected)

        // Once reactivated, observation auto-refreshes again on the next primary reconnect.
        provider.yieldState(.reconnecting(attempt: 1, nextDelaySeconds: 0.5))
        let disconnectsAfterReactivation = transport.disconnectCount
        #expect(await pollUntil {
            guard transport.disconnectCount >= disconnectsAfterReactivation + 1 else { return false }
            return await client.isConnected == false
        })
        provider.yieldState(.connected)
        #expect(await pollUntil {
            let connected = await client.isConnected
            guard connected else { return false }
            return provider.requestCount == 3 && transport.connectedEndpoints.count == 3
        })
        #expect(transport.connectedEndpoints.last?.url.absoluteString == pathC)
        #expect(await client.isObservingConnection)

        await client.stop()
        provider.finishStates()
        #expect(await client.isObservingConnection == false)
    }

    @Test func stopEndsObservationAndIgnoresLaterPrimaryStateChanges() async throws {
        let provider = PointerFakeProvider()
        let transport = PointerFakeTransport()
        let sleeper = PointerManualSleeper()
        let client = PointerInputClient(
            provider: provider,
            transport: transport,
            sleeper: sleeper,
            heartbeatSleeper: PointerManualSleeper()
        )

        await client.startObservingConnection()
        #expect(await pollUntil { provider.connectionStatesCallCount == 1 })
        provider.yieldState(.connected)
        await drainScheduler(yields: 100)

        try await client.click()
        #expect(await client.isConnected)
        await client.move(dx: 5, dy: 6, down: true)
        #expect(await pollUntil { sleeper.pendingCount == 1 })

        let disconnectsBefore = transport.disconnectCount
        await client.stop()

        #expect(await client.isObservingConnection == false)
        #expect(await client.isConnected == false)
        #expect(transport.disconnectCount == disconnectsBefore + 1)
        #expect(sleeper.pendingCount == 0)

        provider.yieldState(.connected)
        provider.yieldState(.disconnected)
        provider.yieldState(.connected)
        await drainScheduler(yields: 300)
        provider.finishStates()

        #expect(provider.requestCount == 1)
        #expect(transport.connectAttempts.count == 1)
        #expect(transport.disconnectCount == disconnectsBefore + 1)
        #expect(transport.sentFrames == ["type:click\n\n"])
        #expect(await client.isConnected == false)
        #expect(await client.isObservingConnection == false)
    }

    // MARK: - Idle Heartbeat

    @Test func idlePingFiresAfterConfiguredIntervalAndReschedules() async throws {
        let provider = PointerFakeProvider()
        let transport = PointerFakeTransport()
        let sleeper = PointerManualSleeper()
        let heartbeatSleeper = PointerManualSleeper()
        let configuration = PointerInputConfiguration(
            idlePingIntervalSeconds: 7,
            pingTimeoutSeconds: 2
        )
        let client = PointerInputClient(
            provider: provider,
            transport: transport,
            sleeper: sleeper,
            configuration: configuration,
            heartbeatSleeper: heartbeatSleeper
        )

        try await client.connect()
        #expect(await pollUntil {
            heartbeatSleeper.recordedCount == 1 && heartbeatSleeper.pendingDurations == [7]
        })
        #expect(transport.pingCount == 0)

        #expect(heartbeatSleeper.resolveNext())
        #expect(await pollUntil {
            transport.pingCount == 1 && heartbeatSleeper.pendingDurations == [7]
        })
        #expect(await pollUntil { transport.pendingPingCount == 0 })
        #expect(provider.requestCount == 1)
        #expect(transport.connectedEndpoints.count == 1)

        #expect(heartbeatSleeper.resolveNext())
        #expect(await pollUntil {
            transport.pingCount == 2 && heartbeatSleeper.pendingDurations == [7]
        })
        #expect(await client.isConnected)
        #expect(transport.disconnectCount == 0)

        await client.stop()
        #expect(heartbeatSleeper.pendingCount == 0)
    }

    @Test func outboundActivityPostponesIdlePing() async throws {
        let provider = PointerFakeProvider()
        let transport = PointerFakeTransport()
        let sleeper = PointerManualSleeper()
        let heartbeatSleeper = PointerManualSleeper()
        let configuration = PointerInputConfiguration(
            idlePingIntervalSeconds: 7,
            pingTimeoutSeconds: 2
        )
        let client = PointerInputClient(
            provider: provider,
            transport: transport,
            sleeper: sleeper,
            configuration: configuration,
            heartbeatSleeper: heartbeatSleeper
        )

        try await client.connect()
        #expect(await pollUntil {
            heartbeatSleeper.recordedCount == 1 && heartbeatSleeper.pendingDurations == [7]
        })

        try await client.button(name: "HOME")
        #expect(await pollUntil {
            heartbeatSleeper.recordedCount == 2 && heartbeatSleeper.pendingDurations == [7]
        })
        #expect(transport.pingCount == 0)
        #expect(transport.sentFrames == ["type:button\nname:HOME\n\n"])

        #expect(heartbeatSleeper.resolveNext())
        #expect(await pollUntil {
            transport.pingCount == 1 && heartbeatSleeper.pendingDurations == [7]
        })
        await client.stop()
    }

    @Test func pingFailureDropsPendingMovesAndAutoReconnectsWithFreshPath() async throws {
        let pathA = "wss://192.168.1.42:3001/resources/pointer-a"
        let pathB = "wss://192.168.1.42:3001/resources/pointer-b"
        let provider = PointerFakeProvider(queuedPaths: [pathA, pathB])
        let transport = PointerFakeTransport()
        let sleeper = PointerManualSleeper()
        let heartbeatSleeper = PointerManualSleeper()
        let configuration = PointerInputConfiguration(
            idlePingIntervalSeconds: 7,
            pingTimeoutSeconds: 2
        )
        let client = PointerInputClient(
            provider: provider,
            transport: transport,
            sleeper: sleeper,
            configuration: configuration,
            heartbeatSleeper: heartbeatSleeper
        )

        await client.startObservingConnection()
        #expect(await pollUntil { provider.connectionStatesCallCount == 1 })
        provider.yieldState(.connected)
        await drainScheduler(yields: 100)

        try await client.connect()
        #expect(transport.connectedEndpoints.first?.url.absoluteString == pathA)
        #expect(await pollUntil {
            heartbeatSleeper.recordedCount == 1 && heartbeatSleeper.pendingDurations == [7]
        })

        await client.move(dx: 99, dy: 1, down: true)
        #expect(await pollUntil { sleeper.pendingCount == 1 })

        transport.enqueuePingFailure(WebOSError.connectionFailed(underlying: "pointer socket dead"))
        #expect(heartbeatSleeper.resolveNext())
        #expect(await pollUntil {
            guard transport.disconnectCount >= 1 else { return false }
            guard provider.requestCount == 2, transport.connectedEndpoints.count == 2 else { return false }
            guard transport.connectedEndpoints.last?.url.absoluteString == pathB else { return false }
            guard sleeper.pendingCount == 0 else { return false }
            return await client.isConnected
        })
        #expect(transport.sentFrames.isEmpty)
        #expect(transport.pingCount == 1)
        #expect(provider.requestCount == 2)
        #expect(await pollUntil {
            heartbeatSleeper.pendingDurations == [7]
        })
        #expect(sleeper.resolveNext() == false)

        try await client.button(name: "HOME")
        #expect(transport.sentFrames == ["type:button\nname:HOME\n\n"])
        #expect(provider.requestCount == 2)
        #expect(transport.connectedEndpoints.last?.url.absoluteString == pathB)

        await client.stop()
        provider.finishStates()
    }

    @Test func pingTimeoutTriggersRecovery() async throws {
        let pathA = "wss://192.168.1.42:3001/resources/pointer-a"
        let pathB = "wss://192.168.1.42:3001/resources/pointer-b"
        let provider = PointerFakeProvider(queuedPaths: [pathA, pathB])
        let transport = PointerFakeTransport(suspendPings: true)
        defer { _ = transport.completeAllPendingPings() }
        let sleeper = PointerManualSleeper()
        let heartbeatSleeper = PointerManualSleeper()
        let configuration = PointerInputConfiguration(
            idlePingIntervalSeconds: 7,
            pingTimeoutSeconds: 3
        )
        let client = PointerInputClient(
            provider: provider,
            transport: transport,
            sleeper: sleeper,
            configuration: configuration,
            heartbeatSleeper: heartbeatSleeper
        )

        try await client.connect()
        #expect(await pollUntil {
            heartbeatSleeper.recordedCount == 1 && heartbeatSleeper.pendingDurations == [7]
        })

        #expect(heartbeatSleeper.resolveNext())
        #expect(await pollUntil {
            transport.pingCount == 1 &&
            transport.pendingPingCount == 1 &&
            heartbeatSleeper.pendingDurations == [3]
        })

        #expect(heartbeatSleeper.resolveNext())
        #expect(await pollUntil {
            guard transport.disconnectCount >= 1 else { return false }
            guard provider.requestCount == 2, transport.connectedEndpoints.count == 2 else { return false }
            guard transport.connectedEndpoints.last?.url.absoluteString == pathB else { return false }
            guard transport.pendingPingCount == 0 else { return false }
            return await client.isConnected
        })
        #expect(transport.pingCount == 1)
        #expect(await pollUntil { heartbeatSleeper.pendingDurations == [7] })

        try await client.click()
        #expect(transport.sentFrames == ["type:click\n\n"])
        #expect(provider.requestCount == 2)
        await client.stop()
    }

    @Test func pingFailureReconnectFailureStopsAndNextOperationRecoversLazily() async throws {
        let pathA = "wss://192.168.1.42:3001/resources/pointer-a"
        let provider = PointerFakeProvider(queuedPaths: [pathA])
        let transport = PointerFakeTransport()
        let sleeper = PointerManualSleeper()
        let heartbeatSleeper = PointerManualSleeper()
        let configuration = PointerInputConfiguration(
            idlePingIntervalSeconds: 7,
            pingTimeoutSeconds: 2
        )
        let client = PointerInputClient(
            provider: provider,
            transport: transport,
            sleeper: sleeper,
            configuration: configuration,
            heartbeatSleeper: heartbeatSleeper
        )

        try await client.connect()
        #expect(await pollUntil {
            heartbeatSleeper.recordedCount == 1 && heartbeatSleeper.pendingDurations == [7]
        })
        provider.enqueueSocketPathError(WebOSError.notConnected)
        transport.enqueuePingFailure(WebOSError.connectionFailed(underlying: "dead"))
        #expect(heartbeatSleeper.resolveNext())
        #expect(await pollUntil {
            provider.requestCount == 2 && transport.disconnectCount >= 1
        })
        await drainScheduler(yields: 300)

        #expect(await client.isConnected == false)
        #expect(provider.requestCount == 2)
        #expect(transport.connectAttempts.count == 1)
        #expect(transport.pingCount == 1)

        try await client.click()
        #expect(provider.requestCount == 3)
        #expect(transport.connectAttempts.count == 2)
        #expect(transport.connectedEndpoints.count == 2)
        #expect(transport.connectedEndpoints.last?.url.absoluteString == defaultPath)
        #expect(transport.sentFrames == ["type:click\n\n"])
        #expect(await client.isConnected)
        await client.stop()
    }

    @Test func stopCancelsIdleHeartbeatWithoutPingOrReconnect() async throws {
        let provider = PointerFakeProvider()
        let transport = PointerFakeTransport()
        let sleeper = PointerManualSleeper()
        let heartbeatSleeper = PointerManualSleeper()
        let configuration = PointerInputConfiguration(
            idlePingIntervalSeconds: 7,
            pingTimeoutSeconds: 2
        )
        let client = PointerInputClient(
            provider: provider,
            transport: transport,
            sleeper: sleeper,
            configuration: configuration,
            heartbeatSleeper: heartbeatSleeper
        )

        try await client.connect()
        #expect(await pollUntil {
            heartbeatSleeper.recordedCount == 1 && heartbeatSleeper.pendingDurations == [7]
        })
        let disconnectsBefore = transport.disconnectCount
        await client.stop()

        #expect(await client.isConnected == false)
        #expect(transport.disconnectCount == disconnectsBefore + 1)
        #expect(heartbeatSleeper.pendingCount == 0)
        #expect(heartbeatSleeper.resolveNext() == false)
        await drainScheduler(yields: 200)
        #expect(transport.pingCount == 0)
        #expect(provider.requestCount == 1)
        #expect(transport.connectAttempts.count == 1)
    }

    @Test func disconnectCancelsIdleHeartbeatWithoutPing() async throws {
        let provider = PointerFakeProvider()
        let transport = PointerFakeTransport()
        let sleeper = PointerManualSleeper()
        let heartbeatSleeper = PointerManualSleeper()
        let configuration = PointerInputConfiguration(
            idlePingIntervalSeconds: 7,
            pingTimeoutSeconds: 2
        )
        let client = PointerInputClient(
            provider: provider,
            transport: transport,
            sleeper: sleeper,
            configuration: configuration,
            heartbeatSleeper: heartbeatSleeper
        )

        try await client.connect()
        #expect(await pollUntil {
            heartbeatSleeper.recordedCount == 1 && heartbeatSleeper.pendingDurations == [7]
        })
        let disconnectsBefore = transport.disconnectCount
        await client.disconnect()

        #expect(await client.isConnected == false)
        #expect(transport.disconnectCount == disconnectsBefore + 1)
        #expect(heartbeatSleeper.pendingCount == 0)
        #expect(heartbeatSleeper.resolveNext() == false)
        await drainScheduler(yields: 200)
        #expect(transport.pingCount == 0)
        #expect(provider.requestCount == 1)
        #expect(transport.connectAttempts.count == 1)
    }

    @Test func observationEndingInvalidatesActiveSocketAndCancelsHeartbeat() async throws {
        let pathA = "wss://192.168.1.42:3001/resources/pointer-a"
        let pathB = "wss://192.168.1.42:3001/resources/pointer-b"
        let provider = PointerFakeProvider(queuedPaths: [pathA, pathB])
        let transport = PointerFakeTransport()
        let sleeper = PointerManualSleeper()
        let heartbeatSleeper = PointerManualSleeper()
        let configuration = PointerInputConfiguration(
            idlePingIntervalSeconds: 7,
            pingTimeoutSeconds: 2
        )
        let client = PointerInputClient(
            provider: provider,
            transport: transport,
            sleeper: sleeper,
            configuration: configuration,
            heartbeatSleeper: heartbeatSleeper
        )

        await client.startObservingConnection()
        #expect(await pollUntil { provider.connectionStatesCallCount == 1 })
        provider.yieldState(.connected)
        await drainScheduler(yields: 100)

        try await client.connect()
        #expect(transport.connectedEndpoints.first?.url.absoluteString == pathA)
        #expect(await pollUntil {
            heartbeatSleeper.recordedCount == 1 && heartbeatSleeper.pendingDurations == [7]
        })

        let disconnectsBefore = transport.disconnectCount
        provider.finishStates()
        #expect(await pollUntil {
            guard transport.disconnectCount >= disconnectsBefore + 1,
                  heartbeatSleeper.pendingCount == 0
            else { return false }
            let observing = await client.isObservingConnection
            let connected = await client.isConnected
            return !observing && !connected
        })
        #expect(heartbeatSleeper.resolveNext() == false)
        await drainScheduler(yields: 200)
        #expect(transport.pingCount == 0)
        #expect(provider.requestCount == 1)

        try await client.click()
        #expect(provider.requestCount == 2)
        #expect(transport.connectedEndpoints.last?.url.absoluteString == pathB)
        #expect(transport.sentFrames == ["type:click\n\n"])
        await client.stop()
    }

    @Test func successfulHeartbeatDoesNotDisturbMoveCoalescingOrFIFOOrdering() async throws {
        let provider = PointerFakeProvider()
        let transport = PointerFakeTransport(suspendSends: true)
        defer { _ = transport.completeAllPendingSends() }
        let sleeper = PointerManualSleeper()
        let heartbeatSleeper = PointerManualSleeper()
        let configuration = PointerInputConfiguration(
            idlePingIntervalSeconds: 7,
            pingTimeoutSeconds: 2
        )
        let client = PointerInputClient(
            provider: provider,
            transport: transport,
            sleeper: sleeper,
            configuration: configuration,
            heartbeatSleeper: heartbeatSleeper
        )

        try await client.connect()
        #expect(await pollUntil {
            heartbeatSleeper.recordedCount == 1 && heartbeatSleeper.pendingDurations == [7]
        })

        await client.move(dx: 4, dy: 2, down: true)
        #expect(await pollUntil { sleeper.pendingCount == 1 })
        #expect(sleeper.resolveNext())
        #expect(await pollUntil { transport.pendingSendCount == 1 })
        #expect(await pollUntil {
            heartbeatSleeper.recordedCount == 2 && heartbeatSleeper.pendingDurations == [7]
        })

        #expect(heartbeatSleeper.resolveNext())
        #expect(await pollUntil {
            transport.pingCount == 1 && heartbeatSleeper.pendingDurations == [7]
        })
        #expect(transport.sentFrames == [moveFrame(dx: 4, dy: 2, down: true)])
        #expect(transport.maxConcurrentSends == 1)

        await client.move(dx: -1, dy: 3, down: false)
        #expect(await pollUntil { sleeper.pendingCount == 1 })
        let clickTask = Task<Void, any Error> { try await client.click() }
        #expect(await pollUntil {
            sleeper.pendingCount == 0 && transport.pendingSendCount == 1
        })

        #expect(transport.completeNextSend())
        #expect(await pollUntil {
            transport.sentFrames.count == 2 && transport.pendingSendCount == 1
        })
        #expect(transport.sentFrames == [
            moveFrame(dx: 4, dy: 2, down: true),
            moveFrame(dx: -1, dy: 3, down: false)
        ])
        #expect(transport.maxConcurrentSends == 1)

        #expect(transport.completeNextSend())
        #expect(await pollUntil { transport.sentFrames.count == 3 })
        #expect(transport.sentFrames == [
            moveFrame(dx: 4, dy: 2, down: true),
            moveFrame(dx: -1, dy: 3, down: false),
            "type:click\n\n"
        ])
        #expect(transport.pendingSendCount == 1)
        #expect(transport.completeNextSend())
        #expect(await pollUntil {
            transport.completedSendCount == 3 && transport.pendingSendCount == 0
        })
        await assertTaskSucceeds(clickTask)
        #expect(transport.maxConcurrentSends == 1)
        #expect(provider.requestCount == 1)

        await client.stop()
    }

    // MARK: - WebOSClient Conformance

    @Test func realWebOSClientProvidesHostAndPointerSocketPath() async throws {
        let profile = TVProfile(
            id: UUID(uuidString: "33333333-3333-3333-3333-333333333333")!,
            name: "Living Room OLED",
            host: defaultHost,
            port: 3001,
            useTLS: true
        )
        let clientTransport = MockWebSocketTransport()
        autoRespondPointerClient(transport: clientTransport)
        let client = WebOSClient(
            transport: clientTransport,
            keychain: InMemoryKeychainStore(),
            sleeper: RecordingSleeper(),
            randomSource: FixedRandomSource(value: 0.5)
        )

        try await client.connect(to: profile)
        #expect(await client.activeProfile == profile)
        #expect(await client.activeTVHost() == profile.host)
        let pointerPath = try await client.requestPointerSocketPath()
        #expect(pointerPath == defaultPath)

        let pointerTransport = MockWebSocketTransport()
        let pointerClient = PointerInputClient(
            provider: client,
            transport: pointerTransport,
            sleeper: PointerManualSleeper(),
            heartbeatSleeper: PointerManualSleeper()
        )
        try await pointerClient.click()
        #expect(await pointerClient.isConnected)
        #expect(pointerTransport.sentFrames == ["type:click\n\n"])
        #expect(pointerTransport.connectedURLs.count == 1)
        #expect(pointerTransport.connectedURLs.first?.0.absoluteString == pointerPath)
        #expect(pointerTransport.connectedURLs.first?.1 == profile.host)

        await pointerClient.stop()
        #expect(await pointerClient.isConnected == false)
        #expect(pointerTransport.disconnectCount == 1)
        await client.disconnect()
        #expect(await client.connectionState == .disconnected)
    }

    // MARK: - Helpers

    private func waitForTimerFlush(sleeper: PointerManualSleeper, expectedSleepCount: Int) async -> Bool {
        await pollUntil {
            sleeper.recordedCount >= expectedSleepCount && sleeper.pendingCount == 0
        }
    }

    private func assertTaskSucceeds(_ task: Task<Void, any Error>) async {
        switch await awaitBounded(task) {
        case .completed(.success):
            return
        case .completed(.failure(let error)):
            Issue.record("Expected task success, got error: \(error)")
        case .timedOut:
            Issue.record("Task timed out")
        }
    }

    private func autoRespondPointerClient(transport: MockWebSocketTransport) {
        transport.onSend = { text, mock in
            guard let envelope = try? SSAPCodec.decode(text), let id = envelope.id else { return }
            switch envelope.type {
            case .register:
                let registered = SSAPEnvelope(
                    id: id,
                    type: .registered,
                    payload: ["client-key": .string("issued-key-123")]
                )
                if let json = try? SSAPCodec.encode(registered) {
                    mock.enqueueInbound(json)
                }
            case .subscribe, .request:
                let payload: [String: JSONValue]
                if envelope.uri == SSAPURI.getPointerInputSocket {
                    payload = ["socketPath": .string("wss://192.168.1.42:3001/resources/pointer")]
                } else {
                    payload = ["returnValue": .bool(true)]
                }
                let response = SSAPEnvelope(id: id, type: .response, uri: envelope.uri, payload: payload)
                if let json = try? SSAPCodec.encode(response) {
                    mock.enqueueInbound(json)
                }
            default:
                break
            }
        }
    }

    private func moveFrame(dx: Int, dy: Int, down: Bool) -> String {
        "type:move\ndx:\(dx)\ndy:\(dy)\ndown:\(down ? 1 : 0)\n\n"
    }

    private func assertPendingMoveFlushesBeforeDiscrete(
        expectedDiscreteFrame: String,
        operation: (PointerInputClient) async throws -> Void
    ) async throws {
        let provider = PointerFakeProvider()
        let transport = PointerFakeTransport()
        let sleeper = PointerManualSleeper()
        let client = PointerInputClient(
            provider: provider,
            transport: transport,
            sleeper: sleeper,
            heartbeatSleeper: PointerManualSleeper()
        )

        await client.move(dx: 3, dy: -2, down: true)
        await client.move(dx: 2, dy: 5, down: true)
        #expect(await pollUntil { sleeper.pendingCount == 1 })
        let sleepCount = sleeper.recordedCount

        try await operation(client)

        let expectedFrames = [moveFrame(dx: 5, dy: 3, down: true), expectedDiscreteFrame]
        #expect(transport.sentFrames == expectedFrames)
        #expect(sleeper.pendingCount == 0)
        #expect(sleeper.recordedCount == sleepCount)
        #expect(provider.requestCount == 1)
        #expect(transport.connectAttempts.count == 1)
        #expect(transport.connectedEndpoints.count == 1)
        #expect(transport.connectedEndpoints.first?.url.absoluteString == defaultPath)
        #expect(await client.isConnected)

        // The cancelled timer must never produce a duplicate trailing move frame.
        await drainScheduler(yields: 200)
        #expect(transport.sentFrames == expectedFrames)
        await client.stop()
        #expect(await client.isConnected == false)
    }
}

// MARK: - Test Doubles

/// Controllable sleeper recording every requested interval and suspending until
/// the test resolves, fails, or cancels the sleep.
final class PointerManualSleeper: TaskSleeper, @unchecked Sendable {
    private struct PendingSleep {
        let id: UUID
        let seconds: Double
        let continuation: CheckedContinuation<Void, any Error>
    }

    private let lock = NSLock()
    private var recordedDurations: [Double] = []
    private var pending: [PendingSleep] = []

    func sleep(seconds: Double) async throws {
        let id = UUID()
        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, any Error>) in
                let shouldCancel: Bool = lock.withLock {
                    recordedDurations.append(seconds)
                    if Task.isCancelled {
                        return true
                    }
                    pending.append(PendingSleep(id: id, seconds: seconds, continuation: continuation))
                    return false
                }
                if shouldCancel {
                    continuation.resume(throwing: CancellationError())
                }
            }
        } onCancel: { [weak self] in
            self?.cancel(id: id)
        }
    }

    private func cancel(id: UUID) {
        let continuation: CheckedContinuation<Void, any Error>? = lock.withLock {
            guard let index = pending.firstIndex(where: { $0.id == id }) else { return nil }
            return pending.remove(at: index).continuation
        }
        continuation?.resume(throwing: CancellationError())
    }

    var durations: [Double] {
        lock.withLock { recordedDurations }
    }

    var recordedCount: Int {
        lock.withLock { recordedDurations.count }
    }

    var pendingCount: Int {
        lock.withLock { pending.count }
    }

    var pendingDurations: [Double] {
        lock.withLock { pending.map(\.seconds) }
    }

    @discardableResult
    func resolveNext() -> Bool {
        let continuation: CheckedContinuation<Void, any Error>? = lock.withLock {
            guard !pending.isEmpty else { return nil }
            return pending.removeFirst().continuation
        }
        guard let continuation else { return false }
        continuation.resume()
        return true
    }

    @discardableResult
    func resolveAll() -> Int {
        let continuations: [CheckedContinuation<Void, any Error>] = lock.withLock {
            let values = pending.map(\.continuation)
            pending.removeAll()
            return values
        }
        for continuation in continuations {
            continuation.resume()
        }
        return continuations.count
    }
}

/// Controllable `PointerSocketProviding` fake with queued paths, optional suspended
/// path requests, and a buffer/replay connection-state stream.
final class PointerFakeProvider: PointerSocketProviding, @unchecked Sendable {
    private struct PendingPathRequest {
        let id: UUID
        let continuation: CheckedContinuation<String, any Error>
    }

    private let lock = NSLock()
    private var defaultPath: String
    private var queuedPaths: [String]
    private var socketPathErrors: [any Error] = []
    private var storedActiveHost: String?
    private var suspendSocketPathRequests: Bool
    private var pendingPathRequests: [PendingPathRequest] = []
    private var requestCountStorage = 0

    private var connectionStatesCallCountStorage = 0
    private var stateContinuations: [UUID: AsyncStream<ConnectionState>.Continuation] = [:]
    private var bufferedStates: [ConnectionState] = []

    init(
        defaultPath: String = "wss://192.168.1.42:3001/resources/pointer",
        queuedPaths: [String] = [],
        activeHost: String? = "192.168.1.42",
        suspendSocketPathRequests: Bool = false
    ) {
        self.defaultPath = defaultPath
        self.queuedPaths = queuedPaths
        self.storedActiveHost = activeHost
        self.suspendSocketPathRequests = suspendSocketPathRequests
    }

    var requestCount: Int {
        lock.withLock { requestCountStorage }
    }

    var pendingPathRequestCount: Int {
        lock.withLock { pendingPathRequests.count }
    }

    var connectionStatesCallCount: Int {
        lock.withLock { connectionStatesCallCountStorage }
    }

    var activeHost: String? {
        get { lock.withLock { storedActiveHost } }
        set { lock.withLock { storedActiveHost = newValue } }
    }

    func enqueueSocketPathError(_ error: any Error) {
        lock.withLock { socketPathErrors.append(error) }
    }

    func requestPointerSocketPath() async throws -> String {
        let id = UUID()
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<String, any Error>) in
                let outcome: (path: String?, error: (any Error)?) = lock.withLock {
                    requestCountStorage += 1
                    if !socketPathErrors.isEmpty {
                        return (nil, socketPathErrors.removeFirst())
                    }
                    if Task.isCancelled {
                        return (nil, CancellationError())
                    }
                    if suspendSocketPathRequests {
                        pendingPathRequests.append(PendingPathRequest(id: id, continuation: continuation))
                        return (nil, nil)
                    }
                    let path = queuedPaths.isEmpty ? defaultPath : queuedPaths.removeFirst()
                    return (path, nil)
                }
                if let error = outcome.error {
                    continuation.resume(throwing: error)
                } else if let path = outcome.path {
                    continuation.resume(returning: path)
                }
            }
        } onCancel: { [weak self] in
            self?.cancelPathRequest(id: id)
        }
    }

    private func cancelPathRequest(id: UUID) {
        let continuation: CheckedContinuation<String, any Error>? = lock.withLock {
            guard let index = pendingPathRequests.firstIndex(where: { $0.id == id }) else { return nil }
            return pendingPathRequests.remove(at: index).continuation
        }
        continuation?.resume(throwing: CancellationError())
    }

    @discardableResult
    func resolveNextPathRequest() -> Bool {
        let result: (CheckedContinuation<String, any Error>, String)? = lock.withLock {
            guard !pendingPathRequests.isEmpty else { return nil }
            let entry = pendingPathRequests.removeFirst()
            let path = queuedPaths.isEmpty ? defaultPath : queuedPaths.removeFirst()
            return (entry.continuation, path)
        }
        guard let (continuation, path) = result else { return false }
        continuation.resume(returning: path)
        return true
    }

    @discardableResult
    func failNextPathRequest(_ error: any Error) -> Bool {
        let continuation: CheckedContinuation<String, any Error>? = lock.withLock {
            guard !pendingPathRequests.isEmpty else { return nil }
            return pendingPathRequests.removeFirst().continuation
        }
        guard let continuation else { return false }
        continuation.resume(throwing: error)
        return true
    }

    func activeTVHost() async -> String? {
        activeHost
    }

    func connectionStates() async -> AsyncStream<ConnectionState> {
        let id = UUID()
        return AsyncStream { [weak self] continuation in
            guard let self else { return }
            self.lock.withLock {
                self.connectionStatesCallCountStorage += 1
                self.stateContinuations[id] = continuation
                let buffered = self.bufferedStates
                self.bufferedStates.removeAll()
                for state in buffered {
                    continuation.yield(state)
                }
            }
            continuation.onTermination = { [weak self] _ in
                self?.removeStateContinuation(id)
            }
        }
    }

    private func removeStateContinuation(_ id: UUID) {
        lock.withLock { _ = stateContinuations.removeValue(forKey: id) }
    }

    func yieldState(_ state: ConnectionState) {
        lock.withLock {
            if stateContinuations.isEmpty {
                bufferedStates.append(state)
            } else {
                for continuation in stateContinuations.values {
                    continuation.yield(state)
                }
            }
        }
    }

    func finishStates() {
        let continuations: [AsyncStream<ConnectionState>.Continuation] = lock.withLock {
            let values = Array(stateContinuations.values)
            stateContinuations.removeAll()
            return values
        }
        for continuation in continuations {
            continuation.finish()
        }
    }
}

struct PointerConnectEndpoint: Sendable, Equatable {
    let url: URL
    let allowedLocalHost: String
}

/// Controllable `WebSocketTransport` fake supporting one-shot connect/send failures
/// and manually gated connect/send suspensions. Gated sends intentionally ignore task
/// cancellation so tests can verify invalidation resumes callers before the gate opens.
final class PointerFakeTransport: WebSocketTransport, @unchecked Sendable {
    private struct PendingConnect {
        let id: UUID
        let endpoint: PointerConnectEndpoint
        let continuation: CheckedContinuation<Void, any Error>
    }

    private struct PendingSend {
        let id: UUID
        let frame: String
        let continuation: CheckedContinuation<Void, any Error>
    }

    private struct PendingPing {
        let id: UUID
        let continuation: CheckedContinuation<Void, any Error>
    }

    private let lock = NSLock()
    private let suspendConnects: Bool
    private let suspendSends: Bool
    private let suspendPings: Bool
    private var connectFailures: [any Error] = []
    private var sendFailures: [any Error] = []
    private var pingFailures: [any Error] = []
    private var connectAttemptsStorage: [PointerConnectEndpoint] = []
    private var connectedEndpointsStorage: [PointerConnectEndpoint] = []
    private var pendingConnects: [PendingConnect] = []
    private var sentFramesStorage: [String] = []
    private var completedSendCountStorage = 0
    private var pendingSends: [PendingSend] = []
    private var inFlightSendCountStorage = 0
    private var maxConcurrentSendsStorage = 0
    private var disconnectCountStorage = 0
    private var pingCountStorage = 0
    private var pendingPings: [PendingPing] = []

    init(suspendConnects: Bool = false, suspendSends: Bool = false, suspendPings: Bool = false) {
        self.suspendConnects = suspendConnects
        self.suspendSends = suspendSends
        self.suspendPings = suspendPings
    }

    func enqueueConnectFailure(_ error: any Error) {
        lock.withLock { connectFailures.append(error) }
    }

    func enqueueSendFailure(_ error: any Error) {
        lock.withLock { sendFailures.append(error) }
    }

    func enqueuePingFailure(_ error: any Error) {
        lock.withLock { pingFailures.append(error) }
    }

    var connectAttempts: [PointerConnectEndpoint] {
        lock.withLock { connectAttemptsStorage }
    }

    var connectedEndpoints: [PointerConnectEndpoint] {
        lock.withLock { connectedEndpointsStorage }
    }

    var pendingConnectCount: Int {
        lock.withLock { pendingConnects.count }
    }

    var sentFrames: [String] {
        lock.withLock { sentFramesStorage }
    }

    var completedSendCount: Int {
        lock.withLock { completedSendCountStorage }
    }

    var pendingSendCount: Int {
        lock.withLock { pendingSends.count }
    }

    var inFlightSendCount: Int {
        lock.withLock { inFlightSendCountStorage }
    }

    var maxConcurrentSends: Int {
        lock.withLock { maxConcurrentSendsStorage }
    }

    var disconnectCount: Int {
        lock.withLock { disconnectCountStorage }
    }

    var pingCount: Int {
        lock.withLock { pingCountStorage }
    }

    var pendingPingCount: Int {
        lock.withLock { pendingPings.count }
    }

    func connect(to url: URL, allowedLocalHost: String) async throws {
        let id = UUID()
        let endpoint = PointerConnectEndpoint(url: url, allowedLocalHost: allowedLocalHost)
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, any Error>) in
            let immediateError: (any Error)? = lock.withLock {
                connectAttemptsStorage.append(endpoint)
                if !connectFailures.isEmpty {
                    return connectFailures.removeFirst()
                }
                if suspendConnects {
                    pendingConnects.append(PendingConnect(
                        id: id,
                        endpoint: endpoint,
                        continuation: continuation
                    ))
                } else {
                    connectedEndpointsStorage.append(endpoint)
                }
                return nil
            }
            if let immediateError {
                continuation.resume(throwing: immediateError)
            } else if !suspendConnects {
                continuation.resume()
            }
        }
    }

    @discardableResult
    func completeNextConnect() -> Bool {
        let continuation: CheckedContinuation<Void, any Error>? = lock.withLock {
            guard !pendingConnects.isEmpty else { return nil }
            let entry = pendingConnects.removeFirst()
            connectedEndpointsStorage.append(entry.endpoint)
            return entry.continuation
        }
        guard let continuation else { return false }
        continuation.resume()
        return true
    }

    @discardableResult
    func completeAllPendingConnects() -> Int {
        let continuations: [CheckedContinuation<Void, any Error>] = lock.withLock {
            let entries = pendingConnects
            pendingConnects.removeAll()
            for entry in entries {
                connectedEndpointsStorage.append(entry.endpoint)
            }
            return entries.map(\.continuation)
        }
        for continuation in continuations {
            continuation.resume()
        }
        return continuations.count
    }

    func send(_ text: String) async throws {
        let id = UUID()
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, any Error>) in
            let immediateError: (any Error)? = lock.withLock {
                sentFramesStorage.append(text)
                inFlightSendCountStorage += 1
                maxConcurrentSendsStorage = max(maxConcurrentSendsStorage, inFlightSendCountStorage)
                if !sendFailures.isEmpty {
                    inFlightSendCountStorage -= 1
                    return sendFailures.removeFirst()
                }
                if suspendSends {
                    pendingSends.append(PendingSend(id: id, frame: text, continuation: continuation))
                } else {
                    inFlightSendCountStorage -= 1
                    completedSendCountStorage += 1
                }
                return nil
            }
            if let immediateError {
                continuation.resume(throwing: immediateError)
            } else if !suspendSends {
                continuation.resume()
            }
        }
    }

    @discardableResult
    func completeNextSend() -> Bool {
        let continuation: CheckedContinuation<Void, any Error>? = lock.withLock {
            guard !pendingSends.isEmpty else { return nil }
            let entry = pendingSends.removeFirst()
            inFlightSendCountStorage -= 1
            completedSendCountStorage += 1
            return entry.continuation
        }
        guard let continuation else { return false }
        continuation.resume()
        return true
    }

    @discardableResult
    func completeAllPendingSends() -> Int {
        let continuations: [CheckedContinuation<Void, any Error>] = lock.withLock {
            let entries = pendingSends
            pendingSends.removeAll()
            inFlightSendCountStorage -= entries.count
            completedSendCountStorage += entries.count
            return entries.map(\.continuation)
        }
        for continuation in continuations {
            continuation.resume()
        }
        return continuations.count
    }

    func receive() async throws -> String {
        throw WebOSError.notConnected
    }

    func ping() async throws {
        let id = UUID()
        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, any Error>) in
                let immediateError: (any Error)? = lock.withLock {
                    pingCountStorage += 1
                    if !pingFailures.isEmpty {
                        return pingFailures.removeFirst()
                    }
                    if Task.isCancelled {
                        return CancellationError()
                    }
                    if suspendPings {
                        pendingPings.append(PendingPing(id: id, continuation: continuation))
                    }
                    return nil
                }
                if let immediateError {
                    continuation.resume(throwing: immediateError)
                } else if !suspendPings {
                    continuation.resume()
                }
            }
        } onCancel: { [weak self] in
            self?.cancelPing(id: id)
        }
    }

    private func cancelPing(id: UUID) {
        let continuation: CheckedContinuation<Void, any Error>? = lock.withLock {
            guard let index = pendingPings.firstIndex(where: { $0.id == id }) else { return nil }
            return pendingPings.remove(at: index).continuation
        }
        continuation?.resume(throwing: CancellationError())
    }

    @discardableResult
    func completeNextPing() -> Bool {
        let continuation: CheckedContinuation<Void, any Error>? = lock.withLock {
            guard !pendingPings.isEmpty else { return nil }
            return pendingPings.removeFirst().continuation
        }
        guard let continuation else { return false }
        continuation.resume()
        return true
    }

    @discardableResult
    func completeAllPendingPings() -> Int {
        let continuations: [CheckedContinuation<Void, any Error>] = lock.withLock {
            let values = pendingPings.map(\.continuation)
            pendingPings.removeAll()
            return values
        }
        for continuation in continuations {
            continuation.resume()
        }
        return continuations.count
    }

    func disconnect() async {
        lock.withLock { disconnectCountStorage += 1 }
    }
}
