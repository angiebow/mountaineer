import SwiftUI

struct HeroHeader: View {
    let badgeIcon: String
    let badgeText: String
    let title: String
    let subtitle: String
    let backgroundIcon: String
    var onMenuTap: (() -> Void)? = nil
    var onBellTap: (() -> Void)? = nil

    var body: some View {
        ZStack(alignment: .bottomLeading) {
            LinearGradient(
                colors: [Theme.heroTop, Theme.heroBottom],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )

            Image(systemName: backgroundIcon)
                .font(.system(size: 170))
                .foregroundStyle(.white.opacity(0.06))
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)

            VStack(alignment: .leading, spacing: 0) {
                topControls
                Spacer()
                VStack(alignment: .leading, spacing: 6) {
                    Text(title)
                        .font(.system(size: 30, weight: .bold, design: .rounded))
                        .foregroundStyle(.white)
                        .lineLimit(2)
                    Text(subtitle)
                        .font(.subheadline)
                        .foregroundStyle(.white.opacity(0.75))
                        .lineLimit(1)
                }
                .padding(.bottom, 36)
            }
            .padding(.horizontal, 20)
            .padding(.top, 16)
        }
        .frame(height: 300)
        .clipShape(RoundedRectangle(cornerRadius: Theme.cornerRadiusLarge, style: .continuous))
    }

    private var topControls: some View {
        HStack(spacing: 10) {
            Circle()
                .fill(.white.opacity(0.15))
                .frame(width: 40, height: 40)
                .overlay(
                    Image(systemName: "person.fill")
                        .foregroundStyle(.white)
                )

            HStack(spacing: 6) {
                Image(systemName: badgeIcon)
                    .font(.caption.weight(.bold))
                Text(badgeText)
                    .font(.caption.weight(.bold))
                    .textCase(.uppercase)
            }
            .foregroundStyle(.white)
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(Theme.accent)
            .clipShape(Capsule())

            Spacer()

            circleButton(icon: "square.grid.2x2.fill", action: onMenuTap)
            circleButton(icon: "bell.fill", action: onBellTap)
        }
    }

    private func circleButton(icon: String, action: (() -> Void)?) -> some View {
        Button {
            action?()
        } label: {
            Image(systemName: icon)
                .font(.subheadline)
                .foregroundStyle(.white)
                .frame(width: 36, height: 36)
                .background(.white.opacity(0.15))
                .clipShape(Circle())
        }
    }
}

#Preview {
    HeroHeader(
        badgeIcon: "figure.hiking",
        badgeText: "Hiking",
        title: "Mount Rinjani Summit",
        subtitle: "Lombok, Indonesia",
        backgroundIcon: "mountain.2.fill"
    )
    .padding()
    .background(Theme.background)
}
