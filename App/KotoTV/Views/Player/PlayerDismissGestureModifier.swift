import SwiftUI

/// Adds interactive pull-down and left-edge swipe-right dismissal gestures to full-screen players
/// so iPhone users can comfortably return one-handed from anywhere on screen.
struct PlayerDismissGestureModifier: ViewModifier {
    let allowVerticalPullDown: Bool
    let isEnabled: Bool
    let onDismiss: () -> Void

    @State private var dragTranslation: CGSize = .zero
    @State private var activeAxis: DismissAxis?

    private enum DismissAxis {
        case pullDown
        case edgeSwipe
    }

    func body(content: Content) -> some View {
        #if os(iOS)
        GeometryReader { proxy in
            content
                .offset(
                    x: activeAxis == .edgeSwipe ? max(0, dragTranslation.width) : 0,
                    y: activeAxis == .pullDown ? max(0, dragTranslation.height) : 0,
                )
                .scaleEffect(dismissScale, anchor: .center)
                .simultaneousGesture(dismissGesture(containerHeight: proxy.size.height))
        }
        #else
        content
        #endif
    }

    #if os(iOS)
    private var dismissScale: CGFloat {
        let distance: CGFloat = switch activeAxis {
            case .pullDown: max(0, dragTranslation.height)
            case .edgeSwipe: max(0, dragTranslation.width)
            case nil: 0
        }
        return max(0.92, 1 - (distance / 1800))
    }

    private func dismissGesture(containerHeight: CGFloat) -> some Gesture {
        DragGesture(minimumDistance: 18)
            .onChanged { value in
                guard isEnabled else { return }
                if activeAxis == nil {
                    let dx = value.translation.width
                    let dy = value.translation.height
                    // Keep edge swipe away from bottom seek/control bars (bottom 170pt)
                    let inSafeEdgeBand = value.startLocation.y < max(160, containerHeight - 170)
                    if value.startLocation.x <= 16, inSafeEdgeBand, dx > 14, abs(dx) > abs(dy) * 1.4 {
                        activeAxis = .edgeSwipe
                    } else if allowVerticalPullDown, value.startLocation.y <= 220, dy > 18, dy > abs(dx) * 1.5 {
                        activeAxis = .pullDown
                    }
                }

                guard activeAxis != nil else { return }
                dragTranslation = value.translation
            }
            .onEnded { value in
                guard let axis = activeAxis else { return }
                let shouldDismiss: Bool = switch axis {
                    case .edgeSwipe:
                        value.translation.width > 95 || value.predictedEndTranslation.width > 210
                    case .pullDown:
                        value.translation.height > 100 || value.predictedEndTranslation.height > 220
                }

                if shouldDismiss {
                    onDismiss()
                } else {
                    withAnimation(.spring(response: 0.28, dampingFraction: 0.85)) {
                        dragTranslation = .zero
                        activeAxis = nil
                    }
                }
            }
    }
    #endif
}

extension View {
    func playerInteractiveDismiss(
        allowVerticalPullDown: Bool = true,
        isEnabled: Bool = true,
        onDismiss: @escaping () -> Void,
    ) -> some View {
        modifier(PlayerDismissGestureModifier(
            allowVerticalPullDown: allowVerticalPullDown,
            isEnabled: isEnabled,
            onDismiss: onDismiss,
        ))
    }
}
