import Foundation

// Rotation is supplied by AVFoundation for the active physical camera. Sensors
// can have different native mounting angles, so never derive this from a fixed
// UIInterfaceOrientation -> degrees table. Snap to a right angle to avoid a
// horizon-levelling crop that would invalidate the focal-length geometry.
struct CameraRotation: Equatable, Sendable {
    let deviceID: String
    let captureAngle: CGFloat
    init?(deviceID: String, captureAngle: CGFloat) {
        guard !deviceID.isEmpty, captureAngle.isFinite else { return nil }
        self.deviceID = deviceID
        self.captureAngle = Self.rightAngle(captureAngle)
    }
    // A quarter turn swaps the buffer's axes. The capture reading follows gravity,
    // so with Portrait Orientation Lock on it can disagree with the portrait frame
    // drawn on screen; capture must then wait rather than save a different crop.
    func producesPortrait(bufferAspect: Double) -> Bool {
        let quarterTurn = captureAngle == 90 || captureAngle == 270
        return quarterTurn == (bufferAspect >= 1)
    }
    static func rightAngle(_ angle: CGFloat) -> CGFloat {
        let wrapped = (angle / 90).rounded() * 90
        return (wrapped.truncatingRemainder(dividingBy: 360) + 360).truncatingRemainder(dividingBy: 360)
    }
}
