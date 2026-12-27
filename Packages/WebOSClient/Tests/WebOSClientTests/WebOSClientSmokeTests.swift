// Copyright (c) 2026 RemoteiOS Contributors
// SPDX-License-Identifier: AGPL-3.0-or-later

import Testing
@testable import WebOSClient

@Test func moduleVersionIsNonEmpty() {
    #expect(!WebOSClientModule.version.isEmpty)
}
