import Testing
@testable import FocusCore

@Test func entersFromNearerEdgeAndLeavesTheSameWay() {
    let left = CatScript(targetX: 300, screenMinX: 0, screenMaxX: 1600)
    #expect(left.startX < 0)
    #expect(left.pose(at: 0).facing == 1)
    let right = CatScript(targetX: 1400, screenMinX: 0, screenMaxX: 1600)
    #expect(right.startX > 1600)
    #expect(right.pose(at: 0).facing == -1)
    #expect(right.pose(at: right.duration).x == right.startX)
    #expect(right.pose(at: right.duration + 5).x == right.startX)
}

@Test func reachesTargetBeforeSwatAndIsStillThere() {
    let s = CatScript(targetX: 700, screenMinX: 0, screenMaxX: 1600)
    #expect(s.pose(at: s.arrive).x == 700)
    #expect(s.arrive < s.swatTime && s.swatTime < s.leave && s.leave < s.duration)
    let atSwat = s.pose(at: s.swatTime)
    #expect(atSwat.x == 700 && !atSwat.walking && atSwat.facing == 0 && atSwat.sit == 1)
    #expect(s.pose(at: s.swatTime - 0.2).paw > 2)   // paw up just before the swat
    #expect(s.pose(at: s.swatTime + 0.01).paw < 1)  // down on the tab
}

@Test func walkTimeIsClamped() {
    #expect(CatScript(targetX: 5, screenMinX: 0, screenMaxX: 1600).walkIn == CatScript.minWalk)
    #expect(CatScript(targetX: 3000, screenMinX: 0, screenMaxX: 6000).walkIn == CatScript.maxWalk)
}

@Test func tabCentresSplitTheStrip() {
    let first = TabGeometry.tabCenterX(windowX: 100, windowWidth: 1000, index: 1, count: 4)
    let last = TabGeometry.tabCenterX(windowX: 100, windowWidth: 1000, index: 4, count: 4)
    #expect(first > 100 && first < last && last < 1100)
    #expect(abs((last - first) - 3 * (820.0 / 4)) < 0.001)
    // Out-of-range indexes clamp instead of walking off the window.
    #expect(TabGeometry.tabCenterX(windowX: 100, windowWidth: 1000, index: 9, count: 4) == last)
    #expect(TabGeometry.tabCenterX(windowX: 100, windowWidth: 1000, index: 1, count: 0) == 600)
}

@Test func safariTabsSpanAlmostTheWholeWindow() {
    // Measured on Safari 26: the tab row runs edge to edge, ~10 pt in from each side.
    let last = TabGeometry.tabCenterX(windowX: 0, windowWidth: 1920, index: 12, count: 12, leading: 10, trailing: 10)
    #expect(abs(last - (1910 - 1900.0 / 24)) < 0.001)
}
