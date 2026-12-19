import CoreGraphics

/// What part of the screen to show when zoomed in. Pure logic, no system calls.
public enum ZoomGeometry {
    /// The centre that leaves the point under the cursor where it is. The picture then glides along with the cursor.
    /// With any other centre the cursor has two positions, on the enlarged picture and on the ordinary one; macOS mixes
    /// them up for a moment at every event, and two cursors are seen. For a cursor on the screen the visible part
    /// never leaves the screen.
    public static func center(cursor: CGPoint, factor: Double, screen: CGRect) -> CGPoint {
        CGPoint(x: cursor.x - (cursor.x - screen.midX) / factor, y: cursor.y - (cursor.y - screen.midY) / factor)
    }
}
