import SwiftUI

struct StatTile: View {
    let title: String
    let value: String
    let subtitle: String
    let icon: String
    let tint: Color
    var onTap: (() -> Void)? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text(title)
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(.white.opacity(0.85))

                Spacer()

                Image(systemName: icon)
                    .font(.caption)
                    .foregroundStyle(.white)
                    .frame(width: 30, height: 30)
                    .background(.white.opacity(0.18))
                    .clipShape(Circle())
            }

            Text(value)
                .font(.system(size: 32, weight: .bold, design: .rounded))
                .foregroundStyle(.white)

            HStack {
                Text(subtitle)
                    .font(.caption)
                    .foregroundStyle(.white.opacity(0.75))

                Spacer()

                Button {
                    onTap?()
                } label: {
                    Image(systemName: "arrow.right")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(tint)
                        .frame(width: 26, height: 26)
                        .background(.white.opacity(0.9))
                        .clipShape(Circle())
                }
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(tint)
        .clipShape(RoundedRectangle(cornerRadius: Theme.cornerRadiusMedium, style: .continuous))
    }
}

#Preview {
    HStack(spacing: 12) {
        StatTile(title: "Nearby Trails", value: "78", subtitle: "Good", icon: "photo.fill", tint: Theme.accent)
        StatTile(title: "Saved Trails", value: "42", subtitle: "Trails", icon: "bookmark.fill", tint: Theme.cardBackgroundElevated)
    }
    .padding()
    .background(Theme.background)
    .preferredColorScheme(.dark)
}
