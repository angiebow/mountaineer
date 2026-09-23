import SwiftUI
import UIKit

struct HeroHeader: View {
    let title: String
    let subtitle: String
    let backgroundIcon: String
    /// A real picture of the mountain; when nil the header keeps its gradient and icon.
    var photo: UIImage? = nil
    /// Who to credit for `photo`, shown as a small caption (a link when it has a URL).
    var credit: HikePhotoCredit? = nil
    /// When set, a small edit button appears to the right of `title`. Nil (the default) hides it —
    /// `HikesView` is the only caller that needs it.
    var onEdit: (() -> Void)? = nil

    var body: some View {
        ZStack(alignment: .bottomLeading) {
            LinearGradient(
                colors: [Theme.heroTop, Theme.heroBottom],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )

            if let photo {
                Color.clear
                    .overlay { Image(uiImage: photo).resizable().scaledToFill() }
                    .clipped()

                // Keeps the title readable over bright skies and snow.
                LinearGradient(
                    colors: [.black.opacity(0.05), .black.opacity(0.7)],
                    startPoint: .top,
                    endPoint: .bottom
                )
            } else {
                Image(systemName: backgroundIcon)
                    .font(.system(size: 170))
                    .foregroundStyle(.white.opacity(0.06))
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
            }

            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 10) {
                    Text(title)
                        .font(.system(size: 30, weight: .bold, design: .rounded))
                        .foregroundStyle(.white)
                        .lineLimit(2)

                    if let onEdit {
                        Button(action: onEdit) {
                            Image(systemName: "pencil")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(.white)
                                .frame(width: 32, height: 32)
                                .background(.white.opacity(0.18), in: Circle())
                        }
                        .accessibilityLabel("Edit Hike Details")
                    }
                }
                Text(subtitle)
                    .font(.subheadline)
                    .foregroundStyle(.white.opacity(0.75))
                    .lineLimit(1)
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 36)
        }
        .frame(height: 300)
        .overlay(alignment: .topTrailing) {
            if photo != nil, let credit {
                creditCaption(credit)
                    .padding(12)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: Theme.cornerRadiusLarge, style: .continuous))
    }

    @ViewBuilder
    private func creditCaption(_ credit: HikePhotoCredit) -> some View {
        let caption = Text(credit.text)
            .font(.caption2)
            .foregroundStyle(.white.opacity(0.9))
            .lineLimit(1)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(.black.opacity(0.45), in: Capsule())

        if let url = credit.url {
            Link(destination: url) { caption }
        } else {
            caption
        }
    }
}

#Preview {
    HeroHeader(
        title: "Mount Rinjani Summit",
        subtitle: "Lombok, Indonesia",
        backgroundIcon: "mountain.2.fill"
    )
    .padding()
    .background(Theme.background)
}
