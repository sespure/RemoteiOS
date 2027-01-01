// Copyright (c) 2026 RemoteiOS Contributors
// SPDX-License-Identifier: MIT

import Testing
@testable import WebOSClient

@Test func moduleVersionIsNonEmpty() {
    #expect(!WebOSClientModule.version.isEmpty)
}
