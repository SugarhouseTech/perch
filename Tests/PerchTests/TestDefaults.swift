import Foundation
import Testing

/// Removing a persistent domain can leave an empty preferences file for
/// every test case. Give each case its own volatile domain instead. The
/// typed getters and setters still use Foundation's conversions.
private final class TestDefaults: UserDefaults {
    let name = "PerchTests.\(UUID().uuidString)"

    init() {
        super.init(suiteName: name)!
    }

    override func object(forKey key: String) -> Any? {
        volatileDomain(forName: name)[key]
    }

    override func set(_ value: Any?, forKey key: String) {
        var values = volatileDomain(forName: name)
        values[key] = value
        setVolatileDomain(values, forName: name)
    }

    override func removeObject(forKey key: String) {
        set(nil, forKey: key)
    }
}

func withDefaults(_ body: (UserDefaults) -> Void) {
    let defaults = TestDefaults()
    defer {
        #expect(defaults.persistentDomain(forName: defaults.name) == nil,
                "Test settings must stay out of the user's Preferences folder")
        defaults.removeVolatileDomain(forName: defaults.name)
        defaults.removePersistentDomain(forName: defaults.name)
    }
    body(defaults)
}

@Suite struct TestDefaultsTests {
    @Test func concurrentSuitesCanUseTheSameKey() {
        withDefaults { first in
            first.set(true, forKey: "enabled")
            withDefaults { second in
                #expect(second.object(forKey: "enabled") == nil)
                second.set(false, forKey: "enabled")
                #expect(first.bool(forKey: "enabled"))
                second.removeObject(forKey: "enabled")
                #expect(second.object(forKey: "enabled") == nil)
            }
            #expect(first.bool(forKey: "enabled"))
        }
    }
}
