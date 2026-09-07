import SwiftUI

struct GlassStatBar: View {
    let value: String
    let label: String
    let icon: String

    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(value)
                    .font(.system(size: 28, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)
                Text(label)
                    .font(.subheadline)
                    .foregroundStyle(.white.opacity(0.7))
            }

            Spacer()

            Image(systemName: icon)
                .foregroundStyle(.white)
                .frame(width: 44, height: 44)
                .background(.white.opacity(0.15))
                .clipShape(Circle())
        }
        .padding(18)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: Theme.cornerRadiusMedium, style: .continuous))
        .background(
            RoundedRectangle(cornerRadius: Theme.cornerRadiusMedium, style: .continuous)
                .fill(Color.black.opacity(0.35))
        )
    }
}

#Preview {
    GlassStatBar(value: "84", label: "Your Hiking Score", icon: "photo.fill")
        .padding()
        .background(Theme.background)
        .preferredColorScheme(.dark)
}
