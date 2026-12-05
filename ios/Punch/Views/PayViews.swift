import SwiftUI

enum TxState: Equatable {
    case idle, sending, done(String), failed(String)
}

/// Payment confirmation: shop, amount, "+1 punch" → Face ID → relayed approve + pay.
struct PaySheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    var request: PayRequest
    @State private var amountText = ""
    @State private var startStamps = 0
    @State private var state = TxState.idle
    @FocusState private var focused: Bool

    private var amount: UInt64? { request.amount ?? USDC.parse(amountText) }
    private var earnsPunch: Bool { (amount ?? 0) >= request.shop.minPurchase.value }
    private var insufficient: Bool { (amount ?? 0) > model.usdcBalance }

    var body: some View {
        NavigationStack {
            Group {
                if case .done(let tx) = state {
                    PaySuccessView(shop: request.shop, amount: amount ?? 0, stamped: earnsPunch,
                                   stamps: max(model.stamps(at: request.shop.id.value), startStamps + (earnsPunch ? 1 : 0)), txHash: tx) { dismiss() }
                } else {
                    confirm
                }
            }
            .background(Color.punchBackground)
            .toolbar {
                if state != .sending, !isDone {
                    ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                }
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("Done") { focused = false }
                }
            }
        }
        .interactiveDismissDisabled(state == .sending)
        .presentationDragIndicator(.visible)
        .onAppear { startStamps = model.stamps(at: request.shop.id.value) }
        .task { await model.refresh() }  // fresh balance before paying
    }

    private var isDone: Bool { if case .done = state { true } else { false } }

    private var confirm: some View {
        VStack(spacing: 22) {
            VStack(spacing: 10) {
                ShopLogo(url: request.shop.logoUrl, size: 72)
                Text(request.shop.name).font(.title3.bold()).foregroundStyle(Color.punchInk)
            }
            .padding(.top, 8)

            if let fixed = request.amount {
                Text(USDC.format(fixed))
                    .font(.system(size: 56, weight: .bold, design: .rounded).monospacedDigit())
                    .foregroundStyle(Color.punchInk)
            } else {
                TextField("0.00", text: $amountText)
                    .keyboardType(.decimalPad)
                    .font(.system(size: 56, weight: .bold, design: .rounded).monospacedDigit())
                    .multilineTextAlignment(.center)
                    .foregroundStyle(Color.punchInk)
                    .focused($focused)
                    .onAppear { focused = true }
            }
            Text("USDC").font(.headline).foregroundStyle(Color.punchMuted).padding(.top, -16)

            HStack(spacing: 8) {
                Image(systemName: earnsPunch ? "seal.fill" : "seal")
                Text(earnsPunch ? "+1 punch" : "Spend \(USDC.format(request.shop.minPurchase.value)) USDC or more for a punch")
            }
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(earnsPunch ? Color.punchAccent : Color.punchMuted)
            .padding(.horizontal, 14).padding(.vertical, 8)
            .background(Color.punchCrema, in: .capsule)
            .animation(.snappy, value: earnsPunch)

            VStack(spacing: 8) {
                LabeledContent("Your balance", value: "\(USDC.format(model.usdcBalance)) USDC")
                LabeledContent("Network fee", value: "Paid by Punch")
            }
            .font(.subheadline)
            .foregroundStyle(Color.punchInk)
            .punchCard()

            Spacer(minLength: 0)
            if case .failed(let msg) = state {
                Text(msg).font(.footnote).foregroundStyle(.red).multilineTextAlignment(.center)
            } else if insufficient {
                Text("Not enough USDC.").font(.footnote).foregroundStyle(.red)
            }
            Button {
                Task { await pay() }
            } label: {
                if state == .sending { ProgressView().tint(.white) } else { Label("Pay with Face ID", systemImage: "faceid") }
            }
            .buttonStyle(.punchPrimary)
            .disabled(amount == nil || amount == 0 || insufficient || state == .sending)
        }
        .padding(24)
    }

    private func pay() async {
        guard let amount else { return }
        focused = false
        state = .sending
        do {
            state = .done(try await model.pay(shop: request.shop, amount: amount))
        } catch {
            state = .failed(error.localizedDescription)
        }
    }
}

struct PaySuccessView: View {
    var shop: Shop
    var amount: UInt64
    var stamped: Bool
    var stamps: Int
    var txHash: String
    var onDone: () -> Void
    @State private var landed = false

    var body: some View {
        VStack(spacing: 24) {
            Spacer()
            ZStack {
                Circle().fill(Color.punchCrema).frame(width: 190, height: 190)
                Circle()
                    .strokeBorder(Color.punchAccent, style: StrokeStyle(lineWidth: 5, dash: [10, 6]))
                    .frame(width: 150, height: 150)
                    .rotationEffect(.degrees(landed ? 0 : -90))
                Image(systemName: stamped ? "cup.and.saucer.fill" : "checkmark")
                    .font(.system(size: 58, weight: .bold))
                    .foregroundStyle(Color.punchAccent)
            }
            .scaleEffect(landed ? 1 : 2.4)
            .rotationEffect(.degrees(landed ? -8 : 20))
            .opacity(landed ? 1 : 0)
            .sensoryFeedback(.impact(weight: .heavy), trigger: landed)

            VStack(spacing: 8) {
                Text(stamped ? "Punched!" : "Paid").font(.largeTitle.bold()).foregroundStyle(Color.punchInk)
                Text("\(USDC.format(amount)) USDC to \(shop.name)").foregroundStyle(Color.punchMuted)
            }
            if stamped {
                StampGrid(filled: stamps, total: shop.requiredStamps.int, slot: 30)
                    .fixedSize()
            }
            Spacer()
            Link(destination: Explorer.tx(txHash)) {
                Label("View on Snowtrace", systemImage: "arrow.up.right.square")
                    .font(.subheadline.weight(.semibold))
            }
            .frame(minHeight: 44)
            Button("Done", action: onDone).buttonStyle(.punchPrimary)
        }
        .padding(24)
        .onAppear { withAnimation(.spring(response: 0.45, dampingFraction: 0.55)) { landed = true } }
    }
}

struct RedeemSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    var shop: Shop
    @State private var state = TxState.idle

    var body: some View {
        VStack(spacing: 22) {
            Image(systemName: "gift.fill").font(.system(size: 56)).foregroundStyle(Color.punchAccent).padding(.top, 24)
            Text("Free item at \(shop.name)").font(.title2.bold()).foregroundStyle(Color.punchInk).multilineTextAlignment(.center)
            switch state {
            case .done(let tx):
                Text("Redeemed. Show this screen at the counter: the shop sees your redemption in its app.")
                    .multilineTextAlignment(.center).foregroundStyle(Color.punchMuted)
                Link(destination: Explorer.tx(tx)) { Label("View on Snowtrace", systemImage: "arrow.up.right.square") }
                Spacer()
                Button("Done") { dismiss() }.buttonStyle(.punchPrimary)
            default:
                Text("This burns \(shop.requiredStamps.int) punches from your card on chain.")
                    .multilineTextAlignment(.center).foregroundStyle(Color.punchMuted)
                if case .failed(let msg) = state { Text(msg).font(.footnote).foregroundStyle(.red) }
                Spacer()
                Button {
                    Task {
                        state = .sending
                        do { state = .done(try await model.redeem(shop: shop)) } catch { state = .failed(error.localizedDescription) }
                    }
                } label: {
                    if state == .sending { ProgressView().tint(.white) } else { Label("Redeem with Face ID", systemImage: "faceid") }
                }
                .buttonStyle(.punchPrimary)
                .disabled(state == .sending)
            }
        }
        .padding(24)
        .background(Color.punchBackground)
        .presentationDetents([.medium])
        .interactiveDismissDisabled(state == .sending)
    }
}

#Preview("Payment success") {
    PaySuccessView(shop: Shop.preview(1, "Corner Coffee", required: 8),
                   amount: 4_500_000, stamped: true, stamps: 6, txHash: "0x1234", onDone: {})
        .background(Color.punchBackground)
}
