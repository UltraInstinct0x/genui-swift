import SwiftUI
import XCTest
@testable import GenuiKit

/// The third set: static display types that need no web view, no network and no action round-trip.
final class GenuiWave3DecodeTests: GenuiTestCase {
    func testBlocks() throws {
        let spec = try decode(fixture: "blocks")
        XCTAssertEqual(spec.items.count, 2)
        guard case .blocks(let first) = spec.items[0].body, case .blocks(let second) = spec.items[1].body else {
            return XCTFail("Two blocks figures were expected")
        }
        XCTAssertEqual(first.title, "Merging pairs")
        XCTAssertEqual(first.caption, "Each cell is a sorted run.")
        XCTAssertNil(first.columns)
        XCTAssertEqual(first.rows.count, 3)
        XCTAssertEqual(first.rows[0].label, "Start")
        XCTAssertEqual(first.rows[0].cells.map { $0?.text }, ["0", "1", "2", "3"])
        XCTAssertEqual(first.rows[0].color, "#64748b")
        XCTAssertNil(first.rows[0].variant)
        XCTAssertEqual(first.rows[1].label, "Round 1")
        XCTAssertEqual(first.rows[2].cells.map { $0?.text }, ["0123"])

        XCTAssertEqual(second.columns, 4)
        XCTAssertEqual(second.rows.count, 2)
        XCTAssertEqual(second.rows[0].variant, .plain)
        XCTAssertEqual(second.rows[0].cells.count, 4)
        XCTAssertEqual(second.rows[0].cells[0]?.tone, .accent)
        XCTAssertEqual(second.rows[0].cells[1]?.tone, .muted)
        XCTAssertNil(second.rows[0].cells[3])
        XCTAssertEqual(second.rows[1].variant, .outline)
        XCTAssertEqual(second.rows[1].cells[2]?.text, "c")
        XCTAssertEqual(second.rows[1].cells[2]?.color, "#e0a458")
        XCTAssertEqual(second.rows[1].cells[2]?.sub, "note")
    }

    func testChart() throws {
        let spec = try decode(fixture: "chart")
        XCTAssertEqual(spec.items.count, 5)

        guard case .chart(let bars) = spec.items[0].body else { return XCTFail("A bars chart was expected") }
        XCTAssertEqual(bars.kind, .bars)
        XCTAssertFalse(bars.horizontal)
        XCTAssertFalse(bars.stacked)
        XCTAssertEqual(bars.series?.count, 2)
        XCTAssertEqual(bars.series?.first?.label, "2025")
        XCTAssertEqual(bars.series?.first?.data.map(\.label), ["Q1", "Q2", "Q3"])
        XCTAssertEqual(bars.series?.first?.data.map(\.value), [30, 45, 38])
        XCTAssertEqual(bars.series?.last?.data.map(\.value), [42, 51, 57])
        XCTAssertTrue(bars.data.isEmpty)

        guard case .chart(let donut) = spec.items[1].body else { return XCTFail("A donut chart was expected") }
        XCTAssertEqual(donut.kind, .donut)
        XCTAssertEqual(donut.data.map(\.label), ["Rent", "Food", "Rest"])
        XCTAssertEqual(donut.data.map(\.value), [45, 25, 30])

        guard case .chart(let line) = spec.items[2].body else { return XCTFail("A line chart was expected") }
        XCTAssertEqual(line.kind, .line)
        XCTAssertEqual(line.palette, ["#4f8ef7", "#3ecf8e"])
        XCTAssertEqual(line.series?.map(\.label), ["This week", "Last week"])
        XCTAssertEqual(line.series?.first?.data.count, 4)

        guard case .chart(let horizontal) = spec.items[3].body else { return XCTFail("A horizontal chart was expected") }
        XCTAssertTrue(horizontal.horizontal)
        XCTAssertEqual(horizontal.kind, .bars)
        XCTAssertEqual(horizontal.data.map(\.label), ["Organic search", "Direct", "Social"])

        guard case .chart(let stacked) = spec.items[4].body else { return XCTFail("A stacked chart was expected") }
        XCTAssertTrue(stacked.stacked)
        XCTAssertEqual(stacked.series?.map(\.label), ["Done", "In progress"])
        XCTAssertEqual(stacked.series?.first?.data.map(\.value), [42, 58, 61])
    }

    func testPlot() throws {
        let spec = try decode(fixture: "plot")
        XCTAssertEqual(spec.items.count, 2)
        guard case .plot(let wave) = spec.items[0].body, case .plot(let shapes) = spec.items[1].body else {
            return XCTFail("Two plots were expected")
        }
        XCTAssertEqual(wave.title, "A wave")
        XCTAssertEqual(wave.xMin ?? 0, -6.28, accuracy: 1e-9)
        XCTAssertEqual(wave.xMax ?? 0, 6.28, accuracy: 1e-9)
        XCTAssertEqual(wave.series.count, 1)
        XCTAssertEqual(wave.series[0].expr, "a*sin(b*x)")
        XCTAssertEqual(wave.series[0].label, "a·sin(bx)")
        XCTAssertNil(wave.series[0].kind)
        XCTAssertEqual(wave.series[0].params.count, 2)
        XCTAssertEqual(wave.series[0].params[0], GenuiPlot.Param(name: "a", value: 1, min: 0.2, max: 2))
        XCTAssertEqual(wave.series[0].params[1], GenuiPlot.Param(name: "b", value: 1, min: 0.5, max: 3))

        XCTAssertEqual(shapes.yMin, -2)
        XCTAssertEqual(shapes.yMax, 2)
        XCTAssertEqual(shapes.series.map(\.kind), [.area, .scatter, .line])
        XCTAssertEqual(shapes.series[2].color, "#e0a458")
    }

    func testEntityCard() throws {
        let spec = try decode(fixture: "entity-card")
        XCTAssertEqual(spec.items.count, 2)
        guard case .entityCard(let ada) = spec.items[0].body, case .entityCard(let mercury) = spec.items[1].body else {
            return XCTFail("Two entity cards were expected")
        }
        XCTAssertEqual(ada.name, "Ada Lovelace")
        XCTAssertEqual(ada.description, "Mathematician")
        XCTAssertNil(ada.image)
        XCTAssertEqual(ada.metadata, [GenuiEntityCard.Fact(label: "Field", value: "Computing")])
        XCTAssertEqual(ada.href, "https://en.wikipedia.org/wiki/Ada_Lovelace")
        XCTAssertEqual(ada.sourceLabel, "Wikipedia")
        XCTAssertEqual(ada.actions, [GenuiEntityCard.Action(label: "More about her", action: "more_ada")])

        XCTAssertEqual(mercury.name, "Mercury")
        XCTAssertEqual(mercury.image, "https://example.com/mercury.jpg")
        XCTAssertEqual(mercury.imageAlt, "Mercury")
        XCTAssertEqual(mercury.metadata.count, 2)
        XCTAssertNil(mercury.href)
        XCTAssertNil(mercury.sourceLabel)
        XCTAssertTrue(mercury.actions.isEmpty)
    }

    func testXPost() throws {
        let spec = try decode(fixture: "x-post")
        XCTAssertEqual(spec.items.count, 2)
        guard case .xPost(let thread) = spec.items[0].body, case .xPost(let single) = spec.items[1].body else {
            return XCTFail("Two X posts were expected")
        }
        XCTAssertEqual(thread.author.name, "Alex Example")
        XCTAssertEqual(thread.author.handle, "alex")
        XCTAssertFalse(thread.author.verified)
        XCTAssertNil(thread.author.avatar)
        XCTAssertEqual(thread.timestamp, "Draft")
        XCTAssertNil(thread.limit)
        XCTAssertEqual(thread.posts.count, 2)
        XCTAssertTrue(thread.posts[0].text.contains("4 times faster"))
        XCTAssertTrue(thread.posts[0].text.contains("https://example.com/build"))
        XCTAssertTrue(thread.posts[0].images.isEmpty)
        XCTAssertNil(thread.posts[0].quote)
        XCTAssertEqual(thread.posts[1].text, "It was the cache. It is always the cache.")

        XCTAssertTrue(single.author.verified)
        XCTAssertEqual(single.author.handle, "ada")
        XCTAssertEqual(single.limit, 25_000)
        XCTAssertEqual(single.posts.count, 1)
        XCTAssertEqual(single.posts[0].images, ["https://example.com/a.png", "/local/b.png"])
        XCTAssertEqual(single.posts[0].quote, GenuiXPost.Quote(text: "Programs must be written for people to read.", name: "Grace Hopper", handle: "grace"))
    }

    func testLinkedInPost() throws {
        let spec = try decode(fixture: "linkedin-post")
        XCTAssertEqual(spec.items.count, 2)
        guard case .linkedInPost(let post) = spec.items[0].body, case .linkedInPost(let mobile) = spec.items[1].body else {
            return XCTFail("Two LinkedIn posts were expected")
        }
        XCTAssertEqual(post.author.name, "Alex Example")
        XCTAssertEqual(post.author.headline, "Product designer")
        XCTAssertNil(post.author.handle)
        XCTAssertTrue(post.text.contains("onboarding"))
        XCTAssertNil(post.device)
        XCTAssertNil(post.timestamp)
        XCTAssertTrue(post.images.isEmpty)

        XCTAssertEqual(mobile.device, .mobile)
        XCTAssertEqual(mobile.timestamp, "2h")
        XCTAssertEqual(mobile.images, ["https://example.com/chart.png"])
        XCTAssertEqual(mobile.author.headline, "Analyst")
    }
}

/// The plugin's aliases, drops and limits for the third set.
final class GenuiWave3RepairTests: GenuiTestCase {
    func testBlocksAliasesAndLimits() throws {
        func fill(_ n: Int, _ ch: String = "x") -> String { String(repeating: ch, count: n) }
        let manyRows = (0..<20).map { _ in #"{"cells":["a"]}"# }.joined(separator: ",")
        let manyCells = (0..<20).map { _ in "\"c\"" }.joined(separator: ",")
        let spec = try decode("""
        {"items":[
          {"type":"blocks","items":[{"title":"Start","cells":["a"]}]},
          {"type":"blocks","data":[{"label":"Lab","cells":[\(manyCells)]}],"columns":99},
          {"type":"blocks","rows":[\(manyRows)],"columns":0},
          {"type":"blocks","rows":[],"title":"empty"},
          {"type":"blocks","rows":[{"label":"none"}]},
          {"type":"blocks","rows":[{"cells":[{"text":"t","tone":"bogus","color":"red","sub":"\(fill(200))"},null,4,{"no":"text"}],"variant":"bogus","label":"\(fill(200))","color":"#abc"}]},
          {"type":"blocks","rows":[{"cells":[{"text":"\(fill(2500))"}]}]}
        ]}
        """)
        guard case .blocks(let aliased) = spec.items[0].body else { return XCTFail("blocks items alias") }
        XCTAssertEqual(aliased.rows[0].label, "Start")
        guard case .blocks(let dataAliased) = spec.items[1].body else { return XCTFail("blocks data alias") }
        XCTAssertEqual(dataAliased.columns, 16)
        XCTAssertEqual(dataAliased.rows[0].cells.count, 16)
        guard case .blocks(let clamped) = spec.items[2].body else { return XCTFail("blocks rows limit") }
        XCTAssertEqual(clamped.rows.count, 14)
        XCTAssertEqual(clamped.columns, 1)
        guard case .blocks(let odd) = spec.items[3].body else { return XCTFail("blocks unusual cells") }
        XCTAssertEqual(odd.rows.count, 1)
        XCTAssertNil(odd.rows[0].cells[0]?.tone)
        XCTAssertNil(odd.rows[0].cells[0]?.color)
        XCTAssertEqual(odd.rows[0].cells[0]?.sub?.count, 128)
        XCTAssertNil(odd.rows[0].cells[1])
        XCTAssertNil(odd.rows[0].cells[2])
        XCTAssertNil(odd.rows[0].cells[3])
        XCTAssertNil(odd.rows[0].variant)
        XCTAssertEqual(odd.rows[0].label?.count, 128)
        XCTAssertEqual(odd.rows[0].color, "#abc")
        guard case .blocks(let longText) = spec.items[4].body else { return XCTFail("blocks cell length") }
        XCTAssertEqual(longText.rows[0].cells[0]?.text.count, 2000)
        // Empty rows, a row without cells and a block with no recoverable rows are dropped.
        XCTAssertEqual(spec.items.count, 5)
    }

    func testChartRulesAndLimits() throws {
        func fill(_ n: Int) -> String { String(repeating: "x", count: n) }
        let manyPoints = (0..<70).map { "{\"label\":\"p\($0)\",\"value\":\($0)}" }.joined(separator: ",")
        let manySeries = (0..<10).map { index in
            "{\"label\":\"s\(index)\",\"data\":[{\"label\":\"a\",\"value\":\(index)}]}"
        }.joined(separator: ",")
        let manyPalette = (0..<15).map { _ in "\"#112233\"" }.joined(separator: ",")
        let spec = try decode("""
        {"items":[
          {"type":"chart"},
          {"type":"chart","data":[]},
          {"type":"chart","data":[{"label":"A","value":1},{"label":"B"},{"value":2},{"label":"C","value":true},{"label":"D","value":"3"},5,{"label":"E","value":20000000000000}],"kind":"pie","horizontal":true,"stacked":true,"filter":"\(fill(100))"},
          {"type":"chart","data":[\(manyPoints)]},
          {"type":"chart","series":[\(manySeries)]},
          {"type":"chart","data":[{"label":"A","value":1}],"palette":[\(manyPalette),"red"]},
          {"type":"chart","data":[{"label":"\(fill(200))","value":1,"color":"nope"}]},
          {"type":"chart","data":[{"label":"A","value":1}],"palette":["red","nope"]},
          {"type":"chart","data":[{"label":"A","value":1}],"kind":"donut"}
        ]}
        """)
        // The first two are dropped: no data/series, and no drawable points.
        guard case .chart(let mixed) = spec.items[0].body else { return XCTFail("chart") }
        XCTAssertEqual(mixed.kind, .bars)
        XCTAssertEqual(mixed.data.map(\.label), ["A", "E"])
        XCTAssertEqual(mixed.data[1].value, 1_000_000_000_000)
        XCTAssertTrue(mixed.horizontal)
        XCTAssertTrue(mixed.stacked)
        XCTAssertEqual(mixed.filter?.count, 64)
        guard case .chart(let capped) = spec.items[1].body else { return XCTFail("chart points cap") }
        XCTAssertEqual(capped.data.count, 60)
        guard case .chart(let seriesCapped) = spec.items[2].body else { return XCTFail("chart series cap") }
        XCTAssertEqual(seriesCapped.series?.count, 8)
        guard case .chart(let paletteCapped) = spec.items[3].body else { return XCTFail("chart palette cap") }
        XCTAssertEqual(paletteCapped.palette?.count, 12)
        guard case .chart(let longLabel) = spec.items[4].body else { return XCTFail("chart label length") }
        XCTAssertEqual(longLabel.data.first?.label.count, 128)
        XCTAssertNil(longLabel.data.first?.color)
        guard case .chart(let noPalette) = spec.items[5].body else { return XCTFail("chart invalid palette") }
        XCTAssertNil(noPalette.palette)
        guard case .chart(let donut) = spec.items[6].body else { return XCTFail("chart donut") }
        XCTAssertEqual(donut.kind, .donut)
        XCTAssertEqual(spec.items.count, 7)
    }

    func testPlotRulesAndLimits() throws {
        func fill(_ n: Int) -> String { String(repeating: "x", count: n) }
        let manySeries = (0..<10).map { "{\"expr\":\"sin(x)\",\"label\":\"s\($0)\"}" }.joined(separator: ",")
        let manyParams = (0..<10).map { "{\"name\":\"p\($0)\",\"value\":1}" }.joined(separator: ",")
        let spec = try decode("""
        {"items":[
          {"type":"plot"},
          {"type":"plot","series":[]},
          {"type":"plot","series":[{"label":"no expr"},{"expr":"x"},{"expr":5},{"expr":"\(fill(600))","params":[\(manyParams)],"kind":"dots"}]},
          {"type":"plot","series":[\(manySeries)],"xMin":2000000,"xMax":-2000000,"yMin":2000000000,"yMax":-2000000000,"title":"\(fill(2500))"},
          {"type":"plot","series":[{"expr":"x","kind":"area","params":[{"name":"\(fill(70))","value":2000000000,"min":-2000000000,"max":2000000000,"step":0,"animateTo":2000000000,"durationMs":999999,"loop":true},{"value":1},{"name":"y","value":0}]}]}
        ]}
        """)
        guard case .plot(let odd) = spec.items[0].body else { return XCTFail("plot series repair") }
        XCTAssertEqual(odd.series.count, 2)
        XCTAssertEqual(odd.series[0].expr, "x")
        XCTAssertEqual(odd.series[1].expr.count, 512)
        XCTAssertEqual(odd.series[1].params.count, 6)
        XCTAssertNil(odd.series[1].kind)
        guard case .plot(let clamped) = spec.items[1].body else { return XCTFail("plot limits") }
        XCTAssertEqual(clamped.series.count, 8)
        XCTAssertEqual(clamped.xMin, 1_000_000)
        XCTAssertEqual(clamped.xMax, -1_000_000)
        XCTAssertEqual(clamped.yMin, 1_000_000_000)
        XCTAssertEqual(clamped.yMax, -1_000_000_000)
        XCTAssertEqual(clamped.title?.count, 2000)
        guard case .plot(let params) = spec.items[2].body else { return XCTFail("plot params") }
        XCTAssertEqual(params.series[0].kind, .area)
        XCTAssertEqual(params.series[0].params.count, 2)
        XCTAssertEqual(params.series[0].params[0].name.count, 64)
        XCTAssertEqual(params.series[0].params[0].value, 1_000_000_000)
        XCTAssertEqual(params.series[0].params[0].min, -1_000_000_000)
        XCTAssertEqual(params.series[0].params[0].max, 1_000_000_000)
        XCTAssertEqual(params.series[0].params[0].step ?? 0, 1e-9, accuracy: 1e-12)
        XCTAssertEqual(params.series[0].params[0].animateTo, 1_000_000_000)
        XCTAssertEqual(params.series[0].params[0].durationMs, 120_000)
        XCTAssertTrue(params.series[0].params[0].loop)
        XCTAssertEqual(params.series[0].params[1], GenuiPlot.Param(name: "y", value: 0))
        XCTAssertEqual(spec.items.count, 3)
    }

    func testEntityCardRulesAndLimits() throws {
        func fill(_ n: Int) -> String { String(repeating: "x", count: n) }
        let manyMeta = (0..<30).map { _ in #"{"label":"L","value":"V"}"# }.joined(separator: ",")
        let manyActions = (0..<12).map { _ in #"{"label":"A","action":"a"}"# }.joined(separator: ",")
        let spec = try decode("""
        {"items":[
          {"type":"entity-card"},
          {"type":"entity-card","name":"N","image":"javascript:alert(1)","href":"javascript:alert(1)","metadata":[{"label":"K","value":"V"},{"label":"K2"},{"value":"V2"},{"label":"K3","value":"V3"}],"actions":[{"label":"A","action":"act"},{"label":"B"},{"action":"c"}],"sourceLabel":"S"},
          {"type":"entity-card","name":"M","image":"data:image/png;base64,AA","href":"/docs/readme.md#L12"},
          {"type":"entity-card","name":"P","image":"//evil.example/x.png","href":"docs/a?b=1"},
          {"type":"entity-card","name":"Q","image":"https://example.com/q.png","href":"mailto:a@b.co"},
          {"type":"entity-card","name":"R","metadata":[\(manyMeta)],"actions":[\(manyActions)]},
          {"type":"entity-card","name":"S","metadata":[{"label":"\(fill(200))","value":"\(fill(2500))"}],"actions":[{"label":"\(fill(130))","action":"\(fill(250))"}],"sourceLabel":"\(fill(200))"},
          {"type":"entity-card","name":"T","image":"https://example.com/\(fill(2100)).png","href":"https://example.com/\(fill(2100))"}
        ]}
        """)
        guard case .entityCard(let ada) = spec.items[0].body else { return XCTFail("entity card") }
        XCTAssertNil(ada.image)
        XCTAssertNil(ada.href)
        XCTAssertEqual(ada.metadata.map(\.label), ["K", "K3"])
        XCTAssertEqual(ada.actions.count, 1)
        XCTAssertEqual(ada.sourceLabel, "S")
        guard case .entityCard(let local) = spec.items[1].body else { return XCTFail("entity card media") }
        XCTAssertNil(local.image)
        XCTAssertEqual(local.href, "/docs/readme.md#L12")
        guard case .entityCard(let protocolRelative) = spec.items[2].body else { return XCTFail("entity card media") }
        XCTAssertNil(protocolRelative.image)
        XCTAssertNil(protocolRelative.href)
        guard case .entityCard(let mail) = spec.items[3].body else { return XCTFail("entity card media") }
        XCTAssertEqual(mail.image, "https://example.com/q.png")
        XCTAssertEqual(mail.href, "mailto:a@b.co")
        guard case .entityCard(let many) = spec.items[4].body else { return XCTFail("entity card limits") }
        XCTAssertEqual(many.metadata.count, 24)
        XCTAssertEqual(many.actions.count, 8)
        guard case .entityCard(let clipped) = spec.items[5].body else { return XCTFail("entity card lengths") }
        XCTAssertEqual(clipped.metadata[0].label.count, 120)
        XCTAssertEqual(clipped.metadata[0].value.count, 2000)
        XCTAssertEqual(clipped.actions[0].label.count, 120)
        XCTAssertEqual(clipped.actions[0].action.count, 200)
        XCTAssertEqual(clipped.sourceLabel?.count, 120)
        guard case .entityCard(let huge) = spec.items[6].body else { return XCTFail("entity card huge") }
        XCTAssertNil(huge.image)
        XCTAssertNil(huge.href)
        XCTAssertEqual(spec.items.count, 7)
    }

    func testXPostRulesAndLimits() throws {
        func fill(_ n: Int) -> String { String(repeating: "x", count: n) }
        let manyPosts = (0..<30).map { _ in #"{"text":"p"}"# }.joined(separator: ",")
        let manyImages = (0..<6).map { "\"https://example.com/\($0).png\"" }.joined(separator: ",")
        let spec = try decode("""
        {"items":[
          {"type":"x-post","posts":[{"text":"hi"}]},
          {"type":"x-post","author":{"name":"A"},"posts":[]},
          {"type":"x-post","author":"Ada","tweets":["first","second"],"timestamp":"now"},
          {"type":"x-post","user":{"name":"B","username":"b","image":"https://example.com/b.png","title":"Head","verified":true},"thread":[{"content":"body alias","media":["https://example.com/1.png"]},{"body":"body2","images":["javascript:x","//host/y.png","data:a","/rel.png"]}],"limit":99999},
          {"type":"x-post","author":{"name":"C"},"posts":[{"text":"q","quote":{"content":"quoted","name":"Q","handle":"qh"}}]},
          {"type":"x-post","author":{"name":"\(fill(200))","username":"\(fill(100))","image":"https://example.com/\(fill(2100)).png"},"posts":[\(manyPosts)],"timestamp":"\(fill(100))"},
          {"type":"x-post","author":{"name":"D"},"posts":[{"text":"\(fill(12000))","images":[\(manyImages)]}],"limit":0},
          {"type":"x-post","author":{"name":"E"},"posts":[{},5],"limit":"big"}
        ]}
        """)
        XCTAssertEqual(spec.items.count, 5)
        guard case .xPost(let stringAuthorAndTweets) = spec.items[0].body else { return XCTFail("x-post") }
        XCTAssertEqual(stringAuthorAndTweets.author.name, "Ada")
        XCTAssertEqual(stringAuthorAndTweets.posts.map(\.text), ["first", "second"])
        XCTAssertEqual(stringAuthorAndTweets.timestamp, "now")
        guard case .xPost(let aliased) = spec.items[1].body else { return XCTFail("x-post aliases") }
        XCTAssertEqual(aliased.author.name, "B")
        XCTAssertEqual(aliased.author.handle, "b")
        XCTAssertEqual(aliased.author.headline, "Head")
        XCTAssertEqual(aliased.author.avatar, "https://example.com/b.png")
        XCTAssertTrue(aliased.author.verified)
        XCTAssertEqual(aliased.limit, 25_000)
        XCTAssertEqual(aliased.posts.count, 2)
        XCTAssertEqual(aliased.posts[0].text, "body alias")
        XCTAssertEqual(aliased.posts[0].images, ["https://example.com/1.png"])
        XCTAssertEqual(aliased.posts[1].text, "body2")
        XCTAssertEqual(aliased.posts[1].images, ["/rel.png"])
        guard case .xPost(let quoted) = spec.items[2].body else { return XCTFail("x-post quote") }
        XCTAssertEqual(quoted.posts[0].quote, GenuiXPost.Quote(text: "quoted", name: "Q", handle: "qh"))
        guard case .xPost(let capped) = spec.items[3].body else { return XCTFail("x-post limits") }
        XCTAssertEqual(capped.author.name.count, 120)
        XCTAssertEqual(capped.author.handle?.count, 60)
        XCTAssertNil(capped.author.avatar)
        XCTAssertEqual(capped.posts.count, 25)
        XCTAssertEqual(capped.timestamp?.count, 80)
        guard case .xPost(let long) = spec.items[4].body else { return XCTFail("x-post text") }
        XCTAssertEqual(long.posts[0].text.count, 10_000)
        XCTAssertEqual(long.posts[0].images.count, 4)
        XCTAssertEqual(long.limit, 1)
    }

    func testLinkedInRulesAndLimits() throws {
        func fill(_ n: Int) -> String { String(repeating: "x", count: n) }
        let manyImages = (0..<6).map { "\"https://example.com/\($0).png\"" }.joined(separator: ",")
        let spec = try decode("""
        {"items":[
          {"type":"linkedin-post","author":{"name":"A"}},
          {"type":"linkedin-post","user":{"name":"A","username":"aa","title":"Head"},"content":"Body alias","media":["https://e.com/a.png","javascript:x"],"device":"mobile","timestamp":"1h"},
          {"type":"linkedin-post","author":{"name":"B"},"body":"Body alias 2","device":"tablet"},
          {"type":"linkedin-post","author":{"name":"\(fill(200))"},"text":"\(fill(6500))","images":[\(manyImages)],"timestamp":"\(fill(100))"},
          {"type":"linkedin-post","author":{"name":"E"},"text":""}
        ]}
        """)
        XCTAssertEqual(spec.items.count, 4)
        guard case .linkedInPost(let aliased) = spec.items[0].body else { return XCTFail("linkedin aliases") }
        XCTAssertEqual(aliased.text, "Body alias")
        XCTAssertEqual(aliased.author.name, "A")
        XCTAssertEqual(aliased.author.handle, "aa")
        XCTAssertEqual(aliased.author.headline, "Head")
        XCTAssertEqual(aliased.images, ["https://e.com/a.png"])
        XCTAssertEqual(aliased.device, .mobile)
        XCTAssertEqual(aliased.timestamp, "1h")
        guard case .linkedInPost(let bodyAlias) = spec.items[1].body else { return XCTFail("linkedin body") }
        XCTAssertEqual(bodyAlias.text, "Body alias 2")
        XCTAssertNil(bodyAlias.device)
        guard case .linkedInPost(let capped) = spec.items[2].body else { return XCTFail("linkedin limits") }
        XCTAssertEqual(capped.author.name.count, 120)
        XCTAssertEqual(capped.text.count, 6000)
        XCTAssertEqual(capped.images.count, 4)
        XCTAssertEqual(capped.timestamp?.count, 80)
        guard case .linkedInPost(let empty) = spec.items[3].body else { return XCTFail("linkedin empty text") }
        XCTAssertEqual(empty.text, "")
    }

    func testQuizStaysPlaceholderAndNodeGatesSurvive() throws {
        let spec = try decode("""
        {"items":[
          {"type":"quiz","question":"2 + 2?","options":[{"label":"3"},{"label":"4","correct":true}]},
          {"type":"chart","data":[{"label":"A","value":1}],"span":3,"when":{"field":"show","op":"eq","value":"yes"},"enableWhen":{"field":"locked","op":"checked"},"disabledReason":"Answer first"}
        ]}
        """)
        guard case .unsupported(let type) = spec.items[0].body else { return XCTFail("quiz should stay a placeholder") }
        XCTAssertEqual(type, "quiz")
        let node = spec.items[1]
        XCTAssertEqual(node.span, 3)
        XCTAssertEqual(node.when, GenuiWhen(field: "show", op: .eq, value: .string("yes")))
        XCTAssertEqual(node.enableWhen, GenuiWhen(field: "locked", op: .checked, value: nil))
        XCTAssertEqual(node.disabledReason, "Answer first")
    }
}

/// The math, chart and social-preview helpers the third set's views run on.
final class GenuiWave3ToolTests: XCTestCase {
    func testChartTicksAndFormats() {
        XCTAssertEqual(GenuiChartMath.niceTicks(0, 10), [0, 5, 10])
        XCTAssertEqual(GenuiChartMath.niceTicks(-3, 9), [-5, 0, 5, 10])
        XCTAssertEqual(GenuiChartMath.niceTicks(0, 0), [0, 1])
        XCTAssertEqual(GenuiChartMath.formatTick(0), "0")
        XCTAssertEqual(GenuiChartMath.formatTick(1000), "1k")
        XCTAssertEqual(GenuiChartMath.formatTick(1200), "1.2k")
        XCTAssertEqual(GenuiChartMath.formatTick(1_500_000), "1.5m")
        XCTAssertEqual(GenuiChartMath.formatTick(2_000_000_000), "2b")
        XCTAssertEqual(GenuiChartMath.formatTick(2.5), "2.5")
        XCTAssertEqual(GenuiChartMath.formatNumber(42), "42")
        XCTAssertEqual(GenuiChartMath.formatNumber(2.555), "2.56")
        XCTAssertEqual(GenuiChartMath.formatNumber(0.1 + 0.2), "0.3")
        XCTAssertEqual(GenuiChartMath.formatPlotTick(100_000), "1.0e+5")
        XCTAssertEqual(GenuiChartMath.formatPlotTick(0.0001), "1.0e-4")
        XCTAssertEqual(GenuiChartMath.formatPlotTick(0), "0")
        XCTAssertEqual(GenuiChartMath.formatPlotTick(2.5), "2.5")
        XCTAssertEqual(GenuiChartPalette.colors.count, 8)
    }

    func testChartSeriesAlignment() {
        let left = GenuiChart.Series(label: "A", data: [
            .init(label: "Q1", value: 1), .init(label: "Q2", value: 2), .init(label: "Q3", value: 3),
        ])
        let right = GenuiChart.Series(label: "B", data: [
            .init(label: "Q1", value: 10), .init(label: "Q2", value: 20),
        ])
        let aligned = GenuiChartSeries.align([left, right])
        XCTAssertEqual(aligned.labels, ["Q1", "Q2", "Q3"])
        XCTAssertEqual(aligned.values.count, 2)
        XCTAssertEqual(aligned.values[0], [1, 2, 3])
        XCTAssertEqual(aligned.values[1], [10, 20, nil])

        // Repeated labels stay apart, keyed by occurrence, and align across series.
        let repeated = GenuiChart.Series(label: "C", data: [.init(label: "X", value: 1), .init(label: "X", value: 2)])
        let same = GenuiChart.Series(label: "D", data: [.init(label: "X", value: 3), .init(label: "X", value: 4)])
        let twice = GenuiChartSeries.align([repeated, same])
        XCTAssertEqual(twice.labels, ["X", "X"])
        XCTAssertEqual(twice.values, [[1, 2], [3, 4]])

        // A label only the second series has is inserted at its own position.
        let other = GenuiChart.Series(label: "E", data: [.init(label: "Q2", value: 5), .init(label: "Q4", value: 6)])
        let interleaved = GenuiChartSeries.align([left, other])
        XCTAssertEqual(interleaved.labels, ["Q1", "Q2", "Q4", "Q3"])
        XCTAssertEqual(interleaved.values[1], [nil, 5, 6, nil])
    }

    func testMathExpressions() {
        func value(_ expression: String, _ x: Double = 0, params: [String: Double] = [:]) -> Double? {
            GenuiMath.compile(expression, params: params)?(x)
        }
        XCTAssertEqual(value("2+3*4"), 14)
        XCTAssertEqual(value("(2+3)*4"), 20)
        XCTAssertEqual(value("2^3^2"), 512)
        XCTAssertEqual(value("-2^2"), -4)
        XCTAssertEqual(value("sin(pi/2)") ?? 0, 1, accuracy: 1e-12)
        XCTAssertEqual(value("cos(0)") ?? 0, 1, accuracy: 1e-12)
        XCTAssertEqual(value("log(100)") ?? 0, 2, accuracy: 1e-12)
        XCTAssertEqual(value("ln(e)") ?? 0, 1, accuracy: 1e-12)
        XCTAssertEqual(value("pow(2,3)"), 8)
        XCTAssertEqual(value("min(3,1,2)"), 1)
        XCTAssertEqual(value("max(1,5)"), 5)
        XCTAssertEqual(value("cbrt(-8)") ?? 0, -2, accuracy: 1e-9)
        XCTAssertEqual(value("abs(-3)%2"), 1)
        XCTAssertEqual(value("1e3"), 1000)
        XCTAssertEqual(value("5."), 5)
        XCTAssertEqual(value(".5"), 0.5)
        XCTAssertEqual(value("a*sin(b*x)", .pi / 2, params: ["a": 2, "b": 0.5]) ?? 0, 2 * sin(0.25 * .pi), accuracy: 1e-12)
        // An undeclared single lowercase letter is an implicit parameter worth 1.
        XCTAssertEqual(value("k*x", 3), 3)
        // Unknown names, unknown functions, trailing input and bad syntax are no program at all.
        XCTAssertNil(value("zz*x"))
        XCTAssertNil(value("foo(1)"))
        XCTAssertNil(value("1+"))
        XCTAssertNil(value("1 2"))
        XCTAssertNil(value(""))
        XCTAssertNil(GenuiMath.compile(String(repeating: "x", count: 513)))
        let deep = String(repeating: "(", count: 34) + "1" + String(repeating: ")", count: 34)
        XCTAssertNil(GenuiMath.compile(deep))

        let samples = GenuiMath.sample("sin(x)", from: 0, to: .pi, count: 240)
        XCTAssertEqual(samples.count, 240)
        XCTAssertEqual(samples.first?.y ?? 1, 0, accuracy: 1e-9)
        XCTAssertEqual(samples.last?.y ?? 1, 0, accuracy: 1e-9)
        XCTAssertEqual(samples.map(\.y).max() ?? 0, 1, accuracy: 1e-4)
        XCTAssertTrue(GenuiMath.sample("sin(x)", from: 1, to: 1).isEmpty)
        XCTAssertTrue(GenuiMath.sample("1/0", from: 0, to: 1).isEmpty)
    }

    func testBlocksInk() {
        let onWhite = GenuiBlockInk.readable(on: "#ffffff")
        XCTAssertNotNil(onWhite)
        XCTAssertNotEqual(onWhite, .white)
        XCTAssertEqual(GenuiBlockInk.readable(on: "#000"), .white)
        XCTAssertNotNil(GenuiBlockInk.readable(on: "#64748b"))
        XCTAssertNotNil(GenuiBlockInk.readable(on: "rgb(10, 20, 30)"))
        XCTAssertNil(GenuiBlockInk.readable(on: "red"))
        XCTAssertNil(GenuiBlockInk.readable(on: "#11223344"))
        XCTAssertNil(GenuiBlockInk.readable(on: nil))
    }

    func testXCountingAndDisplayURLs() {
        let ok = GenuiSocialText.xStatus("hello")
        XCTAssertEqual(ok.weightedLength, 5)
        XCTAssertEqual(ok.remaining, 275)
        XCTAssertEqual(ok.level, .ok)

        let near = GenuiSocialText.xStatus(String(repeating: "a", count: 260))
        XCTAssertEqual(near.remaining, 20)
        XCTAssertEqual(near.level, .near)

        let over = GenuiSocialText.xStatus(String(repeating: "a", count: 285))
        XCTAssertEqual(over.weightedLength, 285)
        XCTAssertEqual(over.remaining, -5)
        XCTAssertEqual(over.level, .over)

        // CJK and emoji weigh 2; a URL is always 23.
        XCTAssertEqual(GenuiSocialText.xStatus("你好").weightedLength, 4)
        XCTAssertEqual(GenuiSocialText.xStatus("😀").weightedLength, 2)
        XCTAssertEqual(GenuiSocialText.xStatus("https://example.com/build").weightedLength, 23)
        XCTAssertEqual(GenuiSocialText.xStatus("x https://example.com/build").weightedLength, 25)
        XCTAssertEqual(GenuiSocialText.xStatus("hello", limit: 100).limit, 100)

        XCTAssertEqual(GenuiSocialText.xDisplayURL("https://www.example.com/build"), "example.com/build")
        XCTAssertEqual(GenuiSocialText.xDisplayURL("http://example.com"), "example.com")
        let long = "https://example.com/" + String(repeating: "a", count: 40)
        let shown = GenuiSocialText.xDisplayURL(long)
        XCTAssertEqual(shown.count, 30)
        XCTAssertTrue(shown.hasSuffix("…"))
    }

    func testSocialTextKeepsContentAndColorsEntities() {
        let plain = GenuiSocialText.attributed("**bold** stays literal", accent: .red)
        XCTAssertEqual(String(plain.characters), "**bold** stays literal")
        let linked = GenuiSocialText.attributed("Read https://www.example.com/a?b=1 then @alex #genui", accent: .red)
        XCTAssertEqual(String(linked.characters), "Read example.com/a?b=1 then @alex #genui")
        XCTAssertTrue(linked.runs.contains { $0.foregroundColor != nil })
        XCTAssertFalse(plain.runs.contains { $0.foregroundColor != nil })
    }

    func testLinkedInFoldAndCounts() {
        XCTAssertEqual(GenuiSocialText.linkedInChars("a😀"), 2)
        let short = GenuiSocialText.linkedInFold("Hello there", device: .desktop)
        XCTAssertFalse(short.truncated)
        XCTAssertEqual(short.visible, "Hello there")
        XCTAssertEqual(short.totalChars, 11)

        let prose = String(repeating: "word ", count: 60)
        let cut = GenuiSocialText.linkedInFold(prose, device: .desktop)
        XCTAssertTrue(cut.truncated)
        XCTAssertLessThanOrEqual(cut.visibleChars, 210)
        XCTAssertGreaterThan(cut.visibleChars, 100)
        XCTAssertEqual(cut.totalChars, prose.unicodeScalars.count)
        XCTAssertFalse(cut.visible.hasSuffix(" "))
        let mobile = GenuiSocialText.linkedInFold(prose, device: .mobile)
        XCTAssertLessThanOrEqual(mobile.visibleChars, 140)
        XCTAssertLessThan(mobile.visibleChars, cut.visibleChars)

        let lines = GenuiSocialText.linkedInFold("a\nb\nc\nd", device: .desktop)
        XCTAssertTrue(lines.truncated)
        XCTAssertEqual(lines.cutBy, .lines)
        XCTAssertEqual(lines.visible, "a\nb\nc")

        // Trailing blank lines past the cut are not a truncation.
        let padded = "Hi\n\n\n\n"
        XCTAssertFalse(GenuiSocialText.linkedInFold(padded, device: .desktop).truncated)

        let note = GenuiSocialText.foldNote(cut, device: .desktop, total: cut.totalChars)
        XCTAssertTrue(note.contains("estimate"))
        XCTAssertTrue(note.contains("see more"))
        XCTAssertTrue(GenuiSocialText.foldNote(short, device: .desktop, total: 11).contains("Whole post visible"))
    }

    func testAvatarStyle() {
        XCTAssertEqual(GenuiAvatarStyle.initials("Ada Lovelace"), "AL")
        XCTAssertEqual(GenuiAvatarStyle.initials("Ada"), "A")
        XCTAssertEqual(GenuiAvatarStyle.initials("  "), "?")
        XCTAssertEqual(GenuiAvatarStyle.initial("Ada Lovelace"), "A")
        XCTAssertEqual(GenuiAvatarStyle.color(for: "Ada Lovelace"), GenuiAvatarStyle.color(for: "Ada Lovelace"))
    }
}
