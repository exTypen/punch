import CoreImage.CIFilterBuiltins
import SwiftUI
import UIKit

extension Color {
    init(light: UInt32, dark: UInt32) {
        func c(_ v: UInt32) -> UIColor {
            UIColor(red: CGFloat(v >> 16 & 0xff) / 255, green: CGFloat(v >> 8 & 0xff) / 255, blue: CGFloat(v & 0xff) / 255, alpha: 1)
        }
        self.init(uiColor: UIColor { $0.userInterfaceStyle == .dark ? c(dark) : c(light) })
    }

    static let punchBackground = Color(light: 0xF7F1E8, dark: 0x16110E)
    static let punchCard = Color(light: 0xFFFDF9, dark: 0x241C17)
    static let punchInk = Color(light: 0x3B2A20, dark: 0xF2E7DA)
    static let punchMuted = Color(light: 0x8A7466, dark: 0xA8968A)
    static let punchAccent = Color(light: 0xB86B32, dark: 0xD99057)
    static let punchCrema = Color(light: 0xEADBC8, dark: 0x3A2E26)
    static let punchSuccess = Color(light: 0x4F7A4A, dark: 0x8DBE85)
}

struct PrimaryButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var enabled
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .frame(maxWidth: .infinity, minHeight: 54)
            .foregroundStyle(.white)
            .background(Color.punchAccent.opacity(enabled ? 1 : 0.45), in: .rect(cornerRadius: 16))
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(.easeOut(duration: 0.15), value: configuration.isPressed)
    }
}

extension ButtonStyle where Self == PrimaryButtonStyle {
    static var punchPrimary: PrimaryButtonStyle { .init() }
}

extension View {
    func punchCard() -> some View {
        padding(16)
            .background(Color.punchCard, in: .rect(cornerRadius: 20))
            .shadow(color: .black.opacity(0.06), radius: 10, y: 4)
    }
}

struct ShopLogo: View {
    var url: String?
    var size: CGFloat = 48
    var body: some View {
        AsyncImage(url: url.flatMap(URL.init(string:))) { img in
            img.resizable().scaledToFill()
        } placeholder: {
            Image(systemName: "cup.and.saucer.fill")
                .font(.system(size: size * 0.45))
                .foregroundStyle(Color.punchAccent)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Color.punchCrema)
        }
        .frame(width: size, height: size)
        .clipShape(.rect(cornerRadius: size * 0.28))
        .accessibilityHidden(true)
    }
}

/// N of M stamp slots, laid out in balanced rows (8 → 4 + 4, 6 → 3 + 3, 10 → 5 + 5).
struct StampGrid: View {
    var filled: Int
    var total: Int
    var slot: CGFloat = 44
    var body: some View {
        let count = max(total, 1)
        let rows = (count + 4) / 5
        let perRow = (count + rows - 1) / rows
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(minimum: 24, maximum: slot), spacing: 12), count: perRow), spacing: 12) {
            ForEach(0..<count, id: \.self) { i in
                let on = i < filled
                Circle()
                    .fill(on ? Color.punchAccent : Color.punchCrema)
                    .overlay {
                        Image(systemName: "cup.and.saucer.fill")
                            .font(.system(size: slot * 0.4))
                            .foregroundStyle(on ? Color.white : Color.punchMuted.opacity(0.5))
                    }
                    .aspectRatio(1, contentMode: .fit)
            }
        }
        .frame(maxWidth: CGFloat(perRow) * slot + CGFloat(perRow - 1) * 12)
        .frame(maxWidth: .infinity)
        .accessibilityElement()
        .accessibilityLabel("\(filled) of \(total) punches")
    }
}

struct StampCardView: View {
    var shop: Shop
    var stamps: Int
    var onRedeem: (() -> Void)?

    var body: some View {
        let required = shop.requiredStamps.int
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 12) {
                ShopLogo(url: shop.logoUrl)
                VStack(alignment: .leading, spacing: 2) {
                    Text(shop.name).font(.headline).foregroundStyle(Color.punchInk)
                    Text("\(min(stamps, required)) of \(required) punches")
                        .font(.subheadline).foregroundStyle(Color.punchMuted)
                }
                Spacer()
                if stamps >= required {
                    Image(systemName: "gift.fill").foregroundStyle(Color.punchAccent).font(.title3)
                }
            }
            StampGrid(filled: stamps, total: required)
            if stamps >= required, let onRedeem {
                Button("Redeem a free item", action: onRedeem).buttonStyle(.punchPrimary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .punchCard()
    }
}

struct ActivityRow: View {
    var activity: Activity
    var shopName: String?
    /// Shop-side row: names the customer instead of the shop.
    var customerView = false

    var body: some View {
        Link(destination: Explorer.tx(activity.txHash)) {
            HStack(spacing: 12) {
                Image(systemName: activity.isRedeem ? "gift.fill" : (activity.stamped == true ? "seal.fill" : "creditcard.fill"))
                    .foregroundStyle(Color.punchAccent)
                    .frame(width: 36, height: 36)
                    .background(Color.punchCrema, in: .circle)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).multilineTextAlignment(.leading).font(.subheadline.weight(.semibold)).foregroundStyle(Color.punchInk)
                    Text(subtitle).multilineTextAlignment(.leading).font(.caption).foregroundStyle(Color.punchMuted)
                }
                Spacer()
                if let amount = activity.amount, !activity.isRedeem {
                    Text("\(USDC.format(amount.value)) USDC").font(.subheadline.monospacedDigit()).foregroundStyle(Color.punchInk)
                }
                Image(systemName: "arrow.up.right.square").font(.caption).foregroundStyle(Color.punchMuted)
            }
            .frame(minHeight: 44)
        }
    }

    private var title: String {
        if customerView {
            let who = shortAddress(activity.customer ?? "a customer")
            return activity.isRedeem ? "Redeemed by \(who)" : "Paid by \(who)"
        }
        let name = shopName ?? "Shop #\(activity.shopId.value)"
        if activity.isRedeem { return "Redeemed at \(name)" }
        return "Paid \(name)"
    }

    private var subtitle: String {
        let place = activity.date?.formatted(date: .abbreviated, time: .shortened) ?? activity.blockNumber.map { "Block \($0.value)" } ?? String(activity.txHash.prefix(10))
        return activity.stamped == true ? "+1 punch · \(place)" : place
    }
}

func qrImage(_ text: String) -> UIImage? {
    let f = CIFilter.qrCodeGenerator()
    f.message = Data(text.utf8)
    f.correctionLevel = "M"
    guard let out = f.outputImage?.transformed(by: CGAffineTransform(scaleX: 12, y: 12)),
          let cg = CIContext().createCGImage(out, from: out.extent) else { return nil }
    return UIImage(cgImage: cg)
}

func shortAddress(_ a: String) -> String { a.count > 12 ? "\(a.prefix(6))…\(a.suffix(4))" : a }

extension Shop {
    /// Preview-only sample data.
    static func preview(_ id: UInt64, _ name: String, required: UInt64) -> Shop {
        Shop(id: Num(id), requiredStamps: Num(required), minPurchase: 2_000_000,
             profile: ShopProfile(name: name, description: "Small-batch espresso bar.", logoUrl: "", lat: 41.03, lng: 28.98, address: "12 Harbor St"))
    }
}

#Preview("Stamp card") {
    VStack(spacing: 16) {
        StampCardView(shop: Shop.preview(1, "Corner Coffee", required: 8), stamps: 5)
        StampCardView(shop: Shop.preview(2, "Harbor Roasters", required: 5), stamps: 5, onRedeem: {})
        ActivityRow(activity: Activity(event: "Paid", shopId: 1, amount: 4_500_000, stamped: true, txHash: "0xabc", blockNumber: 41_000_000), shopName: "Corner Coffee")
    }
    .padding()
    .background(Color.punchBackground)
}
