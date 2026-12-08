import Foundation
import Testing
@testable import TakelineCore

@Suite struct UpdateTests {
    @Test func readsPlainVersionsOnly() {
        #expect(UpdateCheck.version(fromTag: "v0.2.0") == "0.2.0")
        #expect(UpdateCheck.version(fromTag: "1.0") == "1.0")
        #expect(UpdateCheck.version(fromTag: "v1.2.3.4") == "1.2.3.4")
        #expect(UpdateCheck.version(fromTag: "nightly") == nil)
        #expect(UpdateCheck.version(fromTag: "v0.2.0-beta") == nil)
        #expect(UpdateCheck.version(fromTag: "v0.2.0/../../evil") == nil)
        #expect(UpdateCheck.version(fromTag: "v0..2") == nil)
        #expect(UpdateCheck.version(fromTag: "v١.٢") == nil)  // digits of other scripts
        #expect(UpdateCheck.version(fromTag: "v1\u{301}.0") == nil)  // a digit with a combining accent
        #expect(UpdateCheck.version(fromTag: "v1.2.3.4.5") == nil)
        #expect(UpdateCheck.version(fromTag: "") == nil)
    }

    @Test func readsTheRelease() {
        let json = #"{"tag_name": "v0.2.0", "draft": false, "prerelease": false, "html_url": "https://example.com"}"#
        #expect(UpdateCheck.version(fromRelease: Data(json.utf8)) == "0.2.0")
        #expect(UpdateCheck.version(fromRelease: Data(#"{"tag_name": "v0.3.0", "prerelease": true}"#.utf8)) == nil)
        #expect(UpdateCheck.version(fromRelease: Data(#"{"tag_name": "v0.3.0", "draft": true}"#.utf8)) == nil)
        #expect(UpdateCheck.version(fromRelease: Data(#"{"message": "Not Found"}"#.utf8)) == nil)
        #expect(UpdateCheck.version(fromRelease: Data("[1, 2]".utf8)) == nil)
        #expect(UpdateCheck.version(fromRelease: Data("not json".utf8)) == nil)
        var huge = Data(#"{"tag_name": "v9.0.0", "padding": ""#.utf8)
        huge.append(Data(repeating: 0x61, count: UpdateCheck.maxAnswer))
        huge.append(Data(#""}"#.utf8))
        #expect(UpdateCheck.version(fromRelease: huge) == nil)
    }

    @Test func comparesNumberByNumber() {
        #expect(UpdateCheck.isNewer("0.1.1", than: "0.1.0"))
        #expect(UpdateCheck.isNewer("0.10.0", than: "0.9.9"))
        #expect(UpdateCheck.isNewer("1.0", than: "0.99"))
        #expect(!UpdateCheck.isNewer("1.0", than: "1.0.0"))
        #expect(!UpdateCheck.isNewer("0.1.0", than: "0.1.0"))
        #expect(!UpdateCheck.isNewer("0.0.9", than: "0.1.0"))
    }

    @Test func buildsThePageOnGitHub() {
        #expect(UpdateCheck.page(for: "0.2.0")?.absoluteString == "https://github.com/Bouliw/takeline/releases/tag/v0.2.0")
        #expect(UpdateCheck.page(for: "0.2.0@evil.example") == nil)
    }

    @Test func checksOnceADay() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        #expect(UpdateCheck.isDue(lastCheck: nil, now: now))
        #expect(!UpdateCheck.isDue(lastCheck: now.addingTimeInterval(-3600), now: now))
        #expect(UpdateCheck.isDue(lastCheck: now.addingTimeInterval(-86_400), now: now))
        #expect(UpdateCheck.isDue(lastCheck: now.addingTimeInterval(3600), now: now))  // the clock went back
    }

    @Test func announcesEachVersionOnce() {
        #expect(UpdateCheck.shouldAnnounce("0.2.0", current: "0.1.0", alreadyAnnounced: nil))
        #expect(!UpdateCheck.shouldAnnounce("0.2.0", current: "0.1.0", alreadyAnnounced: "0.2.0"))
        #expect(UpdateCheck.shouldAnnounce("0.3.0", current: "0.1.0", alreadyAnnounced: "0.2.0"))
        #expect(!UpdateCheck.shouldAnnounce("0.1.0", current: "0.1.0", alreadyAnnounced: nil))
    }
}
