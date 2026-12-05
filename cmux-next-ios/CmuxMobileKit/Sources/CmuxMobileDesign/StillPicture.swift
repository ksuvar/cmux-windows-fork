#if os(iOS)
import SwiftUI

// scratch bite check only: the modifier the tests call, doing nothing (the code before the fix).
extension View {
    public func cmuxMobileStill(_ still: Bool = true) -> some View { self }
}
#endif
