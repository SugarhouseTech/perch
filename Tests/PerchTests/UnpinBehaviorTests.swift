import Foundation
import Testing
@testable import Perch

@Suite struct UnpinBehaviorTests {
    @Test(arguments: [nil, "not a behaviour", "leaveInView"])
    func anythingElseReadsAsBringingTheWindowForward(stored: String?) {
        withDefaults { defaults in
            defaults.set(stored, forKey: UnpinBehavior.key)
            #expect(UnpinBehavior.stored(in: defaults) == .focus)
        }
    }

    @Test(arguments: UnpinBehavior.allCases)
    func readsWhatSettingsStores(behavior: UnpinBehavior) {
        withDefaults { defaults in
            defaults.set(behavior.rawValue, forKey: UnpinBehavior.key)
            #expect(UnpinBehavior.stored(in: defaults) == behavior)
        }
    }
}
