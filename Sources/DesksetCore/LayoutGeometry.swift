import CoreGraphics

public struct NormalizedRect: Codable, Equatable, Sendable {
    public let x: CGFloat
    public let y: CGFloat
    public let width: CGFloat
    public let height: CGFloat

    public init(x: CGFloat, y: CGFloat, width: CGFloat, height: CGFloat) {
        self.x = x
        self.y = y
        self.width = width
        self.height = height
    }

    public func frame(in screen: CGRect) -> CGRect {
        CGRect(
            x: screen.minX + screen.width * x,
            y: screen.minY + screen.height * y,
            width: screen.width * width,
            height: screen.height * height
        )
    }

    public init(frame: CGRect, in screen: CGRect) {
        x = (frame.minX - screen.minX) / screen.width
        y = (frame.minY - screen.minY) / screen.height
        width = frame.width / screen.width
        height = frame.height / screen.height
    }
}
