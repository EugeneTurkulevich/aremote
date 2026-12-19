import CoreGraphics
import Testing
@testable import PointerEngine

private let screen = CGRect(x: 0, y: 0, width: 1728, height: 1117)

@Test(arguments: [CGPoint(x: 0, y: 0), CGPoint(x: 200, y: 10), CGPoint(x: 864, y: 558.5), CGPoint(x: 1728, y: 1117)], [1, 1.25, 1.5, 2.5])
func zoomKeepsThePointUnderTheCursor(_ cursor: CGPoint, _ factor: Double) {
    let c = ZoomGeometry.center(cursor: cursor, factor: factor, screen: screen)
    let seen = CGPoint(x: screen.midX + (cursor.x - c.x) * factor, y: screen.midY + (cursor.y - c.y) * factor)
    #expect(abs(seen.x - cursor.x) < 0.001 && abs(seen.y - cursor.y) < 0.001)
    // the visible part is inside the screen
    #expect(c.x - screen.width / factor / 2 > -0.001 && c.x + screen.width / factor / 2 < screen.maxX + 0.001)
    #expect(c.y - screen.height / factor / 2 > -0.001 && c.y + screen.height / factor / 2 < screen.maxY + 0.001)
}
