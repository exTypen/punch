import MapKit
import SwiftUI

struct ShopModeView: View {
    @Environment(AppModel.self) private var model
    @AppStorage("shopMode") private var shopMode = false

    var body: some View {
        NavigationStack {
            Group {
                if let shop = model.myShop { ShopDashboardView(shop: shop) } else { RegisterShopView() }
            }
            .background(Color.punchBackground)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button { shopMode = false } label: { Label("Customer mode", systemImage: "person.crop.circle") }
                }
            }
        }
    }
}

// MARK: - Register

struct RegisterShopView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    /// Set when editing the profile of an already registered shop.
    var existing: Shop?
    @State private var name = ""
    @State private var description = ""
    @State private var logoUrl = ""
    @State private var address = ""
    @State private var pin: CLLocationCoordinate2D?
    @State private var position: MapCameraPosition = .userLocation(fallback: .automatic)
    @State private var requiredStamps = 8
    @State private var minPurchase = "2.00"
    @State private var busy = false
    @State private var error: String?

    private var valid: Bool {
        !name.trimmingCharacters(in: .whitespaces).isEmpty && pin != nil && (existing != nil || USDC.parse(minPurchase) != nil)
    }

    var body: some View {
        Form {
            Section("Shop") {
                TextField("Name", text: $name)
                TextField("Description", text: $description)
                TextField("Logo URL (https://…)", text: $logoUrl)
                    .keyboardType(.URL).textInputAutocapitalization(.never).autocorrectionDisabled()
                if let url = URL(string: logoUrl), url.scheme == "https" {
                    HStack { ShopLogo(url: logoUrl, size: 44); Text("Preview").foregroundStyle(Color.punchMuted) }
                }
            }
            Section {
                MapReader { proxy in
                    Map(position: $position) {
                        if let pin { Marker(name.isEmpty ? "Your shop" : name, systemImage: "cup.and.saucer.fill", coordinate: pin).tint(Color.punchAccent) }
                        UserAnnotation()
                    }
                    .onTapGesture { p in if let c = proxy.convert(p, from: .local) { pin = c } }
                }
                .frame(height: 220)
                .listRowInsets(EdgeInsets())
                TextField("Street address", text: $address)
            } header: {
                Text("Location")
            } footer: {
                Text(pin == nil ? "Tap the map to drop a pin on your shop." : "Pin placed. Tap again to move it.")
            }
            if existing == nil {
            Section {
                Stepper("Punches for a free item: \(requiredStamps)", value: $requiredStamps, in: 1...50)
                HStack {
                    Text("Minimum purchase")
                    Spacer()
                    TextField("2.00", text: $minPurchase).keyboardType(.decimalPad).accessibilityIdentifier("minPurchase").multilineTextAlignment(.trailing).frame(width: 90)
                    Text("USDC").foregroundStyle(Color.punchMuted)
                }
            } header: {
                Text("Punch card")
            } footer: {
                Text("Payments go straight to this wallet (\(shortAddress(model.address ?? ""))). Each payment of at least the minimum earns the customer one punch.")
            }
            }
            Section {
                if let error { Text(error).foregroundStyle(.red).font(.footnote) }
                Button { Task { await register() } } label: {
                    if busy { ProgressView().tint(.white) } else { Label(existing == nil ? "Register with Face ID" : "Save with Face ID", systemImage: "faceid") }
                }
                .buttonStyle(.punchPrimary)
                .disabled(!valid || busy)
                .listRowInsets(EdgeInsets())
                .listRowBackground(Color.clear)
            }
        }
        .scrollContentBackground(.hidden)
        .scrollDismissesKeyboard(.immediately)
        .navigationTitle(existing == nil ? "Register your shop" : "Shop profile")
        .onAppear {
            guard let p = existing?.profile, name.isEmpty else { return }
            name = p.name; description = p.description; logoUrl = p.logoUrl; address = p.address
            pin = CLLocationCoordinate2D(latitude: p.lat, longitude: p.lng)
            position = .region(MKCoordinateRegion(center: pin!, latitudinalMeters: 800, longitudinalMeters: 800))
        }
    }

    private func register() async {
        guard let pin else { return }
        busy = true
        error = nil
        defer { busy = false }
        let profile = ShopProfile(name: name.trimmingCharacters(in: .whitespaces), description: description,
                                  logoUrl: logoUrl.trimmingCharacters(in: .whitespaces), lat: pin.latitude, lng: pin.longitude, address: address)
        do {
            if let existing {
                try await model.saveProfile(shopId: existing.id.value, profile)
                dismiss()
            } else if let min = USDC.parse(minPurchase) {
                _ = try await model.registerShop(profile: profile, requiredStamps: UInt64(requiredStamps), minPurchase: min)
            }
        } catch {
            self.error = error.localizedDescription
        }
    }
}

// MARK: - Dashboard

struct ShopDashboardView: View {
    @Environment(AppModel.self) private var model
    var shop: Shop
    @State private var events: [Activity] = []
    @State private var scannedTo: UInt64?
    @State private var loadError: String?
    @State private var amountText = ""
    @State private var qrAmount: UInt64?   // set by "Show QR"; no QR without an amount
    @FocusState private var amountFocused: Bool
    @AppStorage("handedOver") private var handedOver = ""
    @State private var editing = false

    private var today: [Activity] { events.filter { $0.date.map { $0 > .now.addingTimeInterval(-86_400) } ?? true } }
    private var typedAmount: UInt64? { USDC.parse(amountText).flatMap { $0 > 0 ? $0 : nil } }
    private var handed: Set<String> { Set(handedOver.split(separator: ",").map(String.init)) }
    private var pending: [Activity] { events.filter { $0.isRedeem && !handed.contains($0.id) } }

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                if shop.profile == nil {
                    Button { editing = true } label: {
                        Label("Add your shop profile so customers can find you on the map", systemImage: "exclamationmark.circle.fill")
                            .font(.footnote.weight(.medium)).multilineTextAlignment(.leading)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(12)
                            .background(Color.punchCrema, in: .rect(cornerRadius: 12))
                    }
                }
                VStack(spacing: 14) {
                    HStack(spacing: 12) {
                        ShopLogo(url: shop.logoUrl)
                        VStack(alignment: .leading) {
                            Text(shop.name).font(.headline).foregroundStyle(Color.punchInk)
                            Text("Shop #\(shop.id.value) · \(shop.requiredStamps.int) punches = 1 free item").font(.caption).foregroundStyle(Color.punchMuted)
                                .accessibilityIdentifier("shopSubtitle")
                        }
                        Spacer()
                    }
                    if let charge = qrAmount, let img = qrImage(PayRequest.url(shopId: shop.id.value, amount: charge)) {
                        Image(uiImage: img)
                            .interpolation(.none)
                            .resizable()
                            .scaledToFit()
                            .frame(maxWidth: 240)
                            .padding(12)
                            .background(.white, in: .rect(cornerRadius: 16))
                            .accessibilityLabel("Payment QR code for \(USDC.format(charge)) USDC")
                        Text("\(USDC.format(charge)) USDC")
                            .font(.system(size: 40, weight: .bold, design: .rounded).monospacedDigit())
                            .foregroundStyle(Color.punchInk)
                        if charge < shop.minPurchase.value {
                            Text("Below the \(USDC.format(shop.minPurchase.value)) USDC minimum: no punch for this one.")
                                .font(.footnote).foregroundStyle(Color.punchMuted).multilineTextAlignment(.center)
                        }
                        Button("New amount") { qrAmount = nil; amountText = ""; amountFocused = true }
                            .buttonStyle(.bordered)
                            .frame(minHeight: 44)
                    } else {
                        HStack {
                            Text("Amount").foregroundStyle(Color.punchInk)
                            Spacer()
                            TextField("0.00", text: $amountText)
                                .keyboardType(.decimalPad).multilineTextAlignment(.trailing)
                                .font(.title2.weight(.semibold).monospacedDigit())
                                .focused($amountFocused)
                                .accessibilityIdentifier("chargeAmount")
                            Text("USDC").foregroundStyle(Color.punchMuted)
                        }
                        .frame(minHeight: 44)
                        Button { amountFocused = false; qrAmount = typedAmount } label: { Label("Show QR", systemImage: "qrcode") }
                            .buttonStyle(.punchPrimary)
                            .disabled(typedAmount == nil)
                    }
                    Text(qrAmount == nil ? "Enter the order total, then show the QR to the customer." : "The customer scans this to pay and get a punch.")
                        .font(.footnote).foregroundStyle(Color.punchMuted)
                }
                .punchCard()

                HStack(spacing: 12) {
                    Stat(title: "Payments, 24h", value: "\(today.filter { !$0.isRedeem }.count)")
                    Stat(title: "Punches, 24h", value: "\(today.filter { $0.stamped == true }.count)")
                    Stat(title: "USDC, 24h", value: USDC.format(today.filter { !$0.isRedeem }.reduce(0) { $0 + ($1.amount?.value ?? 0) }))
                }

                VStack(alignment: .leading, spacing: 10) {
                    Text("Redemptions to hand over").font(.headline).foregroundStyle(Color.punchInk)
                    if pending.isEmpty {
                        Text("Nothing waiting.").font(.subheadline).foregroundStyle(Color.punchMuted)
                    }
                    ForEach(pending) { r in
                        HStack {
                            Image(systemName: "gift.fill").foregroundStyle(Color.punchAccent)
                            VStack(alignment: .leading) {
                                Text("Free item · \(shortAddress(r.customer ?? ""))").font(.subheadline.weight(.semibold))
                                Text(r.date?.formatted(date: .omitted, time: .shortened) ?? r.blockNumber.map { "Block \($0.value)" } ?? "Just now").font(.caption).foregroundStyle(Color.punchMuted)
                            }
                            Spacer()
                            Button("Handed over") {
                                handedOver = (handed.union([r.id])).joined(separator: ",")
                            }
                            .buttonStyle(.borderedProminent)
                        }
                        .frame(minHeight: 44)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .punchCard()

                VStack(alignment: .leading, spacing: 4) {
                    Text("Recent activity").font(.headline).foregroundStyle(Color.punchInk).padding(.bottom, 6)
                    if let loadError { ErrorBanner(text: loadError) }
                    if events.isEmpty { Text("No payments yet.").font(.subheadline).foregroundStyle(Color.punchMuted) }
                    ForEach(events.prefix(20)) { ActivityRow(activity: $0, customerView: true) }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .punchCard()
            }
            .padding()
        }
        .navigationTitle("Dashboard")
        .toolbar { ToolbarItem(placement: .primaryAction) { Button("Edit profile") { editing = true } } }
        .sheet(isPresented: $editing) { NavigationStack { RegisterShopView(existing: shop) } }
        .refreshable { await load() }
        .task {
            // Poll so new payments and redemptions show up while the shop is open.
            while !Task.isCancelled {
                await load()
                try? await Task.sleep(for: .seconds(10))
            }
        }
    }

    /// Reads Paid / Redeemed logs for this shop: the last ~24h first, then only new blocks on each poll.
    private func load() async {
        do {
            let head = try await RPC.blockNumber()
            let window: UInt64 = 43_200  // ~24h of Fuji blocks at ~2s
            let from = scannedTo.map { $0 + 1 } ?? (head > window ? head - window : 0)
            guard from <= head else { return }
            let new = try await RPC.shopActivity(shopId: shop.id.value, from: from)
            events = new + events
            scannedTo = head
            loadError = nil
        } catch {
            loadError = error.localizedDescription
        }
    }
}

private struct Stat: View {
    var title: String, value: String
    var body: some View {
        VStack(spacing: 4) {
            Text(value).font(.title3.bold().monospacedDigit()).foregroundStyle(Color.punchInk).minimumScaleFactor(0.6).lineLimit(1)
            Text(title).font(.caption2).foregroundStyle(Color.punchMuted).multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 14)
        .background(Color.punchCard, in: .rect(cornerRadius: 16))
    }
}
