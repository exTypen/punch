import SwiftUI

@main
struct PunchApp: App {
    @State private var model = AppModel()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(model)
                .tint(.punchAccent)
                .onOpenURL { url in Task { model.payError = await model.openPayment(url.absoluteString) } }
        }
    }
}

enum AppTab: String { case cards, map, scan, profile }

struct RootView: View {
    @available(iOS 18.0, *)
    private var scanRole: TabRole {
        if #available(iOS 27.0, *) { return .prominent }
        return .search
    }

    @Environment(AppModel.self) private var model
    @AppStorage("tab") private var tab: AppTab = .cards
    @AppStorage("shopMode") private var shopMode = false
    @AppStorage("onboarded") private var onboarded = false

    var body: some View {
        @Bindable var model = model
        Group {
            if !model.hasWallet || !onboarded {
                OnboardingView()
            } else if shopMode {
                ShopModeView()
            } else {
                if #available(iOS 18.0, *) {
                    // Scan sits apart at the trailing edge of the tab bar: .search role on iOS 26, .prominent on iOS 27.
                    TabView(selection: $tab) {
                        Tab("Cards", systemImage: "square.stack.fill", value: AppTab.cards) { CardsView() }
                        Tab("Map", systemImage: "map.fill", value: AppTab.map) { ShopMapView() }
                        Tab("Profile", systemImage: "person.crop.circle.fill", value: AppTab.profile) { ProfileView() }
                        Tab("Scan", systemImage: "qrcode.viewfinder", value: AppTab.scan, role: scanRole) { ScanView() }
                    }
                } else {
                    TabView(selection: $tab) {
                        CardsView().tabItem { Label("Cards", systemImage: "square.stack.fill") }.tag(AppTab.cards)
                        ShopMapView().tabItem { Label("Map", systemImage: "map.fill") }.tag(AppTab.map)
                        ScanView().tabItem { Label("Scan", systemImage: "qrcode.viewfinder") }.tag(AppTab.scan)
                        ProfileView().tabItem { Label("Profile", systemImage: "person.crop.circle.fill") }.tag(AppTab.profile)
                    }
                }
            }
        }
        .sheet(item: $model.pendingPayment) { PaySheet(request: $0) }
        .alert("Can't pay", isPresented: Binding(get: { model.payError != nil }, set: { if !$0 { model.payError = nil } })) {
            Button("OK") {}
        } message: {
            Text(model.payError ?? "")
        }
        .task(id: model.address) { if model.hasWallet { await model.refresh() } }
    }
}

struct OnboardingView: View {
    @Environment(AppModel.self) private var model
    @State private var busy = false
    @State private var error: String?
    @State private var faucet: String?
    @AppStorage("onboarded") private var onboarded = false

    var body: some View {
        VStack(spacing: 28) {
            Spacer()
            ZStack {
                Circle().fill(Color.punchCrema).frame(width: 140, height: 140)
                Image(systemName: "cup.and.saucer.fill").font(.system(size: 60)).foregroundStyle(Color.punchAccent)
            }
            VStack(spacing: 10) {
                Text("Punch").font(.system(.largeTitle, design: .rounded, weight: .bold)).foregroundStyle(Color.punchInk)
                Text("One punch card for every coffee shop.\nPay with USDC, collect punches on chain, get free coffee.")
                    .multilineTextAlignment(.center)
                    .foregroundStyle(Color.punchMuted)
            }
            Spacer()
            VStack(alignment: .leading, spacing: 12) {
                Label("Your key stays in this iPhone's Secure Enclave", systemImage: "lock.shield.fill")
                Label("No seed phrase, no gas: Face ID confirms each payment", systemImage: "faceid")
                Label("A little test USDC is sent to start", systemImage: "dollarsign.circle.fill")
            }
            .font(.subheadline)
            .foregroundStyle(Color.punchInk)
            .frame(maxWidth: .infinity, alignment: .leading)
            .punchCard()

            if let error { Text(error).font(.footnote).foregroundStyle(.red).multilineTextAlignment(.center) }

            if model.hasWallet, let address = model.address {
                VStack(spacing: 6) {
                    Label("Wallet ready", systemImage: "checkmark.seal.fill").font(.headline).foregroundStyle(Color.punchSuccess)
                    Text(address).font(.caption.monospaced()).foregroundStyle(Color.punchInk).textSelection(.enabled)
                    if let faucet { Text(faucet).font(.footnote).foregroundStyle(Color.punchMuted) }
                }
                .multilineTextAlignment(.center)
                Button("Start collecting punches") { onboarded = true }.buttonStyle(.punchPrimary)
            } else {
            Button {
                Task { await create() }
            } label: {
                if busy { ProgressView().tint(.white) } else { Label("Create wallet with Face ID", systemImage: "faceid") }
            }
            .buttonStyle(.punchPrimary)
            .disabled(busy)
            }
        }
        .padding(24)
        .background(Color.punchBackground.ignoresSafeArea())
    }

    private func create() async {
        busy = true
        defer { busy = false }
        do {
            try await model.createWallet()
            faucet = "Requesting test USDC…"
            do {
                try await model.requestFaucet()
                faucet = "Test USDC is on its way."
            } catch {
                faucet = "Faucet unavailable: \(error.localizedDescription)"
            }
        } catch {
            self.error = error.localizedDescription
        }
    }
}
