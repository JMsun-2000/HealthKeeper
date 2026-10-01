//
//  HealthKeeperHomeView.swift
//  HealthKeeper
//

import SwiftUI

private enum HomeSectionHeadingStyle {
    /// 较深深空灰（略偏蓝）
    static let fill = Color(red: 0.12, green: 0.14, blue: 0.18)
}

struct HealthKeeperHomeView: View {
    var body: some View {
        NavigationStack {
            GeometryReader { geometry in
                let scanCardHeight = geometry.size.height * 0.5

                VStack(alignment: .leading, spacing: 12) {
                    CartoonOutlinedText(
                        text: "健康小管家",
                        font: .system(.title2, design: .rounded, weight: .heavy),
                        fill: HomeSectionHeadingStyle.fill,
                        outline: .white.opacity(0.95),
                        outlineWidth: 1.4
                    )
                    .padding(.horizontal, 20)
                    .padding(.top, 4)

                    scanLinksCard
                        .frame(height: scanCardHeight)
                        .padding(.horizontal, 8)

                    CartoonOutlinedText(
                        text: "卫生小贴士",
                        font: .system(.title2, design: .rounded, weight: .heavy),
                        fill: HomeSectionHeadingStyle.fill,
                        outline: .white.opacity(0.95),
                        outlineWidth: 1.4
                    )
                    .padding(.horizontal, 20)

                    ScrollView {
                        HygieneTipsGallery()
                            .padding(.horizontal, 16)
                            .padding(.vertical, 12)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 12))
                    .padding(.horizontal, 20)
                    .padding(.bottom, 8)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            }
            .background(Color(.systemGroupedBackground))
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(for: ScanKind.self) { kind in
                ScanView(kind: kind)
            }
        }
    }

    private var scanLinksCard: some View {
        VStack(spacing: 0) {
            ForEach(Array(ScanKind.allCases.enumerated()), id: \.element.id) { index, kind in
                NavigationLink(value: kind) {
                    HStack(alignment: .center, spacing: 24) {
                        ScanKindRowIcon(kind: kind, rowIndex: index)

                        ScanKindRowLabels(kind: kind, rowIndex: index)

                        Spacer(minLength: 12)

                        ScanKindRowChevron(rowIndex: index)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                    .padding(.leading, 20)
                    .padding(.trailing, 24)
                    .contentShape(Rectangle())
                }
                .buttonStyle(CartoonRowButtonStyle())
                .navigationLinkIndicatorVisibility(.hidden)
                .frame(maxWidth: .infinity, maxHeight: .infinity)

                if index < ScanKind.allCases.count - 1 {
                    Divider()
                        .padding(.leading, 108)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 12))
    }
}

// MARK: - Cartoon scan row pieces

private struct ScanKindRowLabels: View {
    let kind: ScanKind
    let rowIndex: Int

    @State private var appeared = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            CartoonOutlinedText(
                text: kind.title,
                font: .system(.title, design: .rounded, weight: .heavy),
                fill: kind.cartoonTitleColor,
                outline: .white.opacity(0.95),
                outlineWidth: 1.4
            )
            .frame(maxWidth: .infinity, alignment: .leading)

            Text(kind.subtitle)
                .font(.system(.title3, design: .rounded, weight: .semibold))
                .foregroundStyle(kind.cartoonSubtitleColor)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(minWidth: 0, maxWidth: .infinity, alignment: .leading)
        .offset(x: appeared ? 0 : 18)
        .opacity(appeared ? 1 : 0)
        .onAppear {
            withAnimation(.spring(response: 0.55, dampingFraction: 0.68).delay(0.06 + Double(rowIndex) * 0.1)) {
                appeared = true
            }
        }
    }
}

private struct ScanKindRowChevron: View {
    let rowIndex: Int

    @State private var nudge = false

    var body: some View {
        Image(systemName: "chevron.right")
            .font(.system(.title3, design: .rounded, weight: .heavy))
            .foregroundStyle(Color(red: 0.55, green: 0.58, blue: 0.68))
            .offset(x: nudge ? 4 : 0)
            .onAppear {
                withAnimation(.easeInOut(duration: 0.85).repeatForever(autoreverses: true).delay(0.2 + Double(rowIndex) * 0.15)) {
                    nudge = true
                }
            }
            .accessibilityHidden(true)
    }
}

private struct ScanKindRowIcon: View {
    let kind: ScanKind
    let rowIndex: Int

    @State private var entrance = false
    @State private var wiggle = false

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 30)) { timeline in
            let t = timeline.date.timeIntervalSinceReferenceDate + Double(rowIndex) * 0.7
            let bob = sin(t * 2.2) * 3.5

            ZStack {
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .fill(kind.cartoonShadowColor.opacity(0.35))
                    .frame(width: 64, height: 64)
                    .offset(x: 4, y: 6)

                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .fill(kind.iconGradient)
                    .overlay {
                        RoundedRectangle(cornerRadius: 22, style: .continuous)
                            .strokeBorder(kind.cartoonOutlineColor, lineWidth: 3)
                    }
                    .overlay {
                        RoundedRectangle(cornerRadius: 22, style: .continuous)
                            .strokeBorder(.white.opacity(0.65), lineWidth: 2)
                            .padding(3)
                    }
                    .frame(width: 64, height: 64)

                Image(systemName: kind.systemImage)
                    .font(.system(size: 32, weight: .bold))
                    .symbolRenderingMode(.palette)
                    .foregroundStyle(.white, kind.cartoonAccentColor)
                    .symbolEffect(.bounce, value: entrance)
                    .rotationEffect(.degrees(wiggle ? 6 : -4))
            }
            .offset(y: bob)
            .scaleEffect(entrance ? 1 : 0.55)
            .rotationEffect(.degrees(entrance ? 0 : -12))
        }
        .frame(width: 64, height: 64)
        .onAppear {
            withAnimation(.spring(response: 0.5, dampingFraction: 0.55).delay(Double(rowIndex) * 0.08)) {
                entrance = true
            }
            withAnimation(.easeInOut(duration: 1.1).repeatForever(autoreverses: true).delay(0.35)) {
                wiggle = true
            }
        }
        .accessibilityHidden(true)
    }
}

private struct CartoonOutlinedText: View {
    let text: String
    let font: Font
    let fill: Color
    var fillGradient: LinearGradient?
    let outline: Color
    let outlineWidth: CGFloat

    var body: some View {
        ZStack {
            ForEach(outlineOffsets, id: \.self) { offset in
                Text(text)
                    .font(font)
                    .lineLimit(1)
                    .minimumScaleFactor(0.65)
                    .foregroundStyle(outline)
                    .offset(x: offset.x, y: offset.y)
            }
            Group {
                if let fillGradient {
                    Text(text)
                        .font(font)
                        .lineLimit(1)
                        .minimumScaleFactor(0.65)
                        .foregroundStyle(fillGradient)
                } else {
                    Text(text)
                        .font(font)
                        .lineLimit(1)
                        .minimumScaleFactor(0.65)
                        .foregroundStyle(fill)
                }
            }
        }
        .lineLimit(1)
        .minimumScaleFactor(0.65)
    }

    private var outlineOffsets: [CGPoint] {
        let w = outlineWidth
        return [
            CGPoint(x: w, y: 0),
            CGPoint(x: -w, y: 0),
            CGPoint(x: 0, y: w),
            CGPoint(x: 0, y: -w),
            CGPoint(x: w, y: w),
            CGPoint(x: -w, y: -w),
            CGPoint(x: w, y: -w),
            CGPoint(x: -w, y: w),
        ]
    }
}

private struct CartoonRowButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(.spring(response: 0.28, dampingFraction: 0.62), value: configuration.isPressed)
    }
}

private extension ScanKind {
    var iconGradient: LinearGradient {
        switch self {
        case .teeth:
            LinearGradient(
                colors: [
                    Color(red: 0.45, green: 0.92, blue: 1.0),
                    Color(red: 0.12, green: 0.68, blue: 0.95),
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        case .face:
            LinearGradient(
                colors: [
                    Color(red: 1.0, green: 0.72, blue: 0.86),
                    Color(red: 0.72, green: 0.52, blue: 0.98),
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        }
    }

    var cartoonTitleColor: Color {
        switch self {
        case .teeth: Color(red: 0.0, green: 0.48, blue: 0.72)
        case .face: Color(red: 0.58, green: 0.28, blue: 0.78)
        }
    }

    var cartoonSubtitleColor: Color {
        switch self {
        case .teeth: Color(red: 0.15, green: 0.58, blue: 0.68)
        case .face: Color(red: 0.62, green: 0.38, blue: 0.72)
        }
    }

    var cartoonOutlineColor: Color {
        switch self {
        case .teeth: Color(red: 0.05, green: 0.38, blue: 0.58)
        case .face: Color(red: 0.42, green: 0.18, blue: 0.62)
        }
    }

    var cartoonShadowColor: Color {
        switch self {
        case .teeth: Color(red: 0.05, green: 0.35, blue: 0.55)
        case .face: Color(red: 0.38, green: 0.15, blue: 0.55)
        }
    }

    var cartoonAccentColor: Color {
        switch self {
        case .teeth: Color(red: 0.75, green: 0.95, blue: 1.0)
        case .face: Color(red: 1.0, green: 0.88, blue: 0.95)
        }
    }
}

#Preview {
    HealthKeeperHomeView()
}
