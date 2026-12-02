import Foundation
import Testing
@testable import MetroidAdvanceLauncherPlusKit

@Suite struct ModelTests {
    @Test func theSupportedROMMatchesOnlyItsSizeAndHash() {
        #expect(SupportedROM.matches(size: 8_388_608, sha1: SupportedROM.sha1.uppercased()))
        #expect(!SupportedROM.matches(size: 8_388_608 + 1, sha1: SupportedROM.sha1))
        #expect(!SupportedROM.matches(size: 8_388_608, sha1: String(repeating: "0", count: 40)))
    }
}
