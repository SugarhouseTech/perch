import Foundation
import Testing
@testable import Perch

@Suite struct EditionTests {
    @Test func theBuildFlagsPickTheEdition() {
        #if PERCH_MAS
        #expect(Edition.current == .store)
        #elseif PERCH_DIRECT
        #expect(Edition.current == .direct)
        #else
        #expect(Edition.current == .source)
        #endif
    }

    @Test func onlyTheStoreBuildDoesWithoutAccessibility() {
        #expect(Edition.source.usesAccessibility && Edition.direct.usesAccessibility)
        #expect(!Edition.store.usesAccessibility && !Edition.store.forwardsEvents)
        #expect(!Edition.store.opensAtLoginOnFirstLaunch)
    }

    /// Guideline 3.1.1: nothing in the store build may lead to another way
    /// to buy, and the website's page for Perch sells the download.
    @Test func theStoreBuildNeverLinksToThePageThatSellsTheDownload() {
        let store = Edition.store.helpLink.url
        #expect(store != PerchInfo.website)
        #expect(store.host != PerchInfo.website.host)
        #expect(Edition.direct.helpLink.url == PerchInfo.website)
    }
}
