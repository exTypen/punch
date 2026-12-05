@preconcurrency import AVFoundation
import CoreLocation
import MapKit
import SwiftUI

// MARK: - Cards

struct CardsView: View {
    @Environment(AppModel.self) private var model
    @State private var redeeming: Shop?

    private var cards: [(shop: Shop, stamps: Int)] {
        (model.account?.stamps ?? []).compactMap { b in
            guard b.balance.value > 0, let shop = model.shop(b.shopId.value) else { return nil }
            return (shop, b.balance.int)
        }
        .sorted { Double($0.stamps) / Double(max($0.shop.requiredStamps.int, 1)) > Double($1.stamps) / Double(max($1.shop.requiredStamps.int, 1)) }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    BalanceHeader()
                    if let err = model.loadError { ErrorBanner(text: err) }
                    if cards.isEmpty {
                        EmptyState(icon: "cup.and.saucer", title: "No punches yet",
                                   text: "Pay at a coffee shop on Punch and your first punch lands here.")
                    }
                    ForEach(cards, id: \.shop.id) { card in
                        NavigationLink(value: card.shop) {
                            StampCardView(shop: card.shop, stamps: card.stamps) { redeeming = card.shop }
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding()
            }
            .background(Color.punchBackground)
            .navigationTitle("Cards")
            .task { await model.refresh() }
            .navigationDestination(for: Shop.self) { ShopDetailView(shop: $0) }
            .refreshable { await model.refresh() }
            .sheet(item: $redeeming) { RedeemSheet(shop: $0) }
        }
    }
}

struct BalanceHeader: View {
    @Environment(AppModel.self) private var model
    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 4) {
                Text("USDC balance").font(.subheadline).foregroundStyle(.white.opacity(0.8))
                Text(USDC.format(model.usdcBalance))
                    .font(.system(size: 36, weight: .bold, design: .rounded).monospacedDigit())
                    .foregroundStyle(.white)
            }
            Spacer()
            Image(systemName: "cup.and.saucer.fill").font(.system(size: 40)).foregroundStyle(.white.opacity(0.35))
        }
        .padding(20)
        .background(LinearGradient(colors: [Color(light: 0x6F4429, dark: 0x5A3622), Color(light: 0xB86B32, dark: 0x8F5227)],
                                   startPoint: .topLeading, endPoint: .bottomTrailing),
                    in: .rect(cornerRadius: 22))
        .accessibilityElement(children: .combine)
    }
}

struct EmptyState: View {
    var icon: String, title: String, text: String
    var body: some View {
        VStack(spacing: 10) {
            Image(systemName: icon).font(.system(size: 40)).foregroundStyle(Color.punchAccent)
            Text(title).font(.headline).foregroundStyle(Color.punchInk)
            Text(text).font(.subheadline).foregroundStyle(Color.punchMuted).multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 32)
        .punchCard()
    }
}

struct ErrorBanner: View {
    var text: String
    var body: some View {
        Label(text, systemImage: "wifi.exclamationmark")
            .font(.footnote)
            .foregroundStyle(Color.punchInk)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(12)
            .background(Color.red.opacity(0.12), in: .rect(cornerRadius: 12))
    }
}

// MARK: - Map

struct ShopMapView: View {
    @Environment(AppModel.self) private var model
    @State private var selected: Shop?
    @State private var location = CLLocationManager()
    @State private var position: MapCameraPosition = .automatic

    var body: some View {
        NavigationStack {
            Map(position: $position) {
                UserAnnotation()
                ForEach(model.shops.filter { $0.latitude != nil && $0.longitude != nil }) { shop in
                    Annotation(shop.name, coordinate: CLLocationCoordinate2D(latitude: shop.latitude!, longitude: shop.longitude!)) {
                        Button { selected = shop } label: {
                            Image(systemName: "cup.and.saucer.fill")
                                .font(.system(size: 16))
                                .foregroundStyle(.white)
                                .frame(width: 40, height: 40)
                                .background(Color.punchAccent, in: .circle)
                                .overlay(Circle().stroke(.white, lineWidth: 2))
                                .shadow(radius: 3)
                        }
                        .accessibilityLabel(shop.name)
                    }
                }
            }
            .mapControls { MapUserLocationButton(); MapCompass() }
            .overlay(alignment: .top) {
                if model.shops.isEmpty {
                    Text(model.loadError == nil ? "No shops registered yet" : "Couldn't load shops")
                        .font(.footnote.weight(.medium))
                        .padding(.horizontal, 14).padding(.vertical, 8)
                        .background(.regularMaterial, in: .capsule)
                        .padding(.top, 8)
                }
            }
            .navigationTitle("Map")
            .navigationBarTitleDisplayMode(.inline)
            .navigationDestination(item: $selected) { ShopDetailView(shop: $0) }
            .onAppear { location.requestWhenInUseAuthorization() }
        }
    }
}

// MARK: - Shop detail

struct ShopDetailView: View {
    @Environment(AppModel.self) private var model
    var shop: Shop
    @State private var redeeming = false

    var body: some View {
        let stamps = model.stamps(at: shop.id.value)
        let activity = (model.account?.recent ?? []).filter { $0.shopId == shop.id }
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                HStack(spacing: 14) {
                    ShopLogo(url: shop.logoUrl, size: 72)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(shop.name).font(.title2.bold()).foregroundStyle(Color.punchInk)
                        if let a = shop.address, !a.isEmpty {
                            Label(a, systemImage: "mappin.and.ellipse").font(.subheadline).foregroundStyle(Color.punchMuted)
                        }
                    }
                }
                if let d = shop.description, !d.isEmpty {
                    Text(d).foregroundStyle(Color.punchInk)
                }

                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        Text("Your punch card").font(.headline)
                        Spacer()
                        Text("\(min(stamps, shop.requiredStamps.int))/\(shop.requiredStamps.int)").font(.headline.monospacedDigit())
                    }
                    .foregroundStyle(Color.punchInk)
                    StampGrid(filled: stamps, total: shop.requiredStamps.int)
                    Text("One punch for every purchase of \(USDC.format(shop.minPurchase.value)) USDC or more. \(shop.requiredStamps.int) punches = one free item.")
                        .font(.footnote).foregroundStyle(Color.punchMuted)
                    if stamps >= shop.requiredStamps.int {
                        Button("Redeem a free item") { redeeming = true }.buttonStyle(.punchPrimary)
                    }
                }
                .punchCard()

                Button {
                    model.pendingPayment = PayRequest(shop: shop, amount: nil)
                } label: {
                    Label("Pay here", systemImage: "creditcard.fill")
                }
                .buttonStyle(.punchPrimary)

                Text("Your activity here").font(.headline).foregroundStyle(Color.punchInk).padding(.top, 8)
                if activity.isEmpty {
                    Text("No payments yet.").font(.subheadline).foregroundStyle(Color.punchMuted)
                } else {
                    VStack(spacing: 4) {
                        ForEach(activity) { ActivityRow(activity: $0, shopName: shop.name) }
                    }
                    .punchCard()
                }
            }
            .padding()
        }
        .background(Color.punchBackground)
        .navigationTitle(shop.name)
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $redeeming) { RedeemSheet(shop: shop) }
    }
}

// MARK: - Scan

struct ScanView: View {
    @Environment(AppModel.self) private var model
    @State private var manual = false
    @State private var invalid: String?
    @State private var code = ""
    private let hasCamera = AVCaptureDevice.default(for: .video) != nil

    var body: some View {
        NavigationStack {
            VStack(spacing: 20) {
                ZStack {
                    if hasCamera {
                        QRScanner { code in handle(code) }
                    } else {
                        VStack(spacing: 10) {
                            Image(systemName: "camera.fill").font(.largeTitle)
                            Text("Camera unavailable on this device").font(.subheadline)
                        }
                        .foregroundStyle(Color.punchMuted)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .background(Color.punchCrema)
                    }
                    RoundedRectangle(cornerRadius: 24).stroke(Color.punchAccent, style: StrokeStyle(lineWidth: 4, dash: [28, 14]))
                        .padding(40)
                }
                .clipShape(.rect(cornerRadius: 28))
                .frame(maxHeight: 360)

                Text("Point the camera at the Punch QR code at the counter.")
                    .multilineTextAlignment(.center)
                    .foregroundStyle(Color.punchMuted)
                if let invalid { Text(invalid).font(.footnote).foregroundStyle(.red) }

                // Fallback when there is no camera (simulator) or the code was shared as a link.
                HStack(spacing: 8) {
                    TextField("punch://pay?shop=…", text: $code)
                        .textInputAutocapitalization(.never).autocorrectionDisabled().keyboardType(.URL)
                        .font(.footnote.monospaced())
                        .padding(.horizontal, 12).frame(minHeight: 44)
                        .background(Color.punchCard, in: .rect(cornerRadius: 12))
                        .accessibilityIdentifier("payCode")
                        .onSubmit { handle(code) }
                    PasteButton(payloadType: String.self) { strings in
                        guard let s = strings.first else { return }
                        Task { @MainActor in code = s; handle(s) }
                    }
                    .labelStyle(.iconOnly)
                    .buttonBorderShape(.roundedRectangle(radius: 12))
                    Button("Open") { handle(code) }
                        .buttonStyle(.bordered)
                        .disabled(code.isEmpty)
                }

                Button { manual = true } label: { Label("Choose shop and amount", systemImage: "keyboard") }
                    .buttonStyle(.punchPrimary)
                Spacer(minLength: 0)
            }
            .padding()
            .background(Color.punchBackground)
            .navigationTitle("Scan to pay")
            .sheet(isPresented: $manual) { ManualPayPicker() }
        }
    }

    private func handle(_ code: String) {
        guard model.pendingPayment == nil else { return }
        guard let url = URL(string: code.trimmingCharacters(in: .whitespacesAndNewlines)), PayRequest.parse(url) != nil else {
            invalid = "That's not a Punch payment code."
            return
        }
        invalid = nil
        Task { await model.openPayment(url) }
    }
}

struct ManualPayPicker: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List(model.shops) { shop in
                Button {
                    dismiss()
                    model.pendingPayment = PayRequest(shop: shop, amount: nil)
                } label: {
                    HStack(spacing: 12) {
                        ShopLogo(url: shop.logoUrl, size: 40)
                        VStack(alignment: .leading) {
                            Text(shop.name).foregroundStyle(Color.punchInk)
                            Text("\(model.stamps(at: shop.id.value))/\(shop.requiredStamps.int) punches")
                                .font(.caption).foregroundStyle(Color.punchMuted)
                        }
                    }
                }
            }
            .overlay { if model.shops.isEmpty { ContentUnavailableView("No shops yet", systemImage: "cup.and.saucer") } }
            .navigationTitle("Pay a shop")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } } }
        }
    }
}

struct QRScanner: UIViewControllerRepresentable {
    var onCode: (String) -> Void
    func makeUIViewController(context: Context) -> ScannerController {
        let vc = ScannerController()
        vc.onCode = onCode
        return vc
    }
    func updateUIViewController(_ vc: ScannerController, context: Context) { vc.onCode = onCode }
}

final class ScannerController: UIViewController, @preconcurrency AVCaptureMetadataOutputObjectsDelegate {
    var onCode: ((String) -> Void)?
    nonisolated(unsafe) private let session = AVCaptureSession()
    private var preview: AVCaptureVideoPreviewLayer?

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .black
        guard let device = AVCaptureDevice.default(for: .video),
              let input = try? AVCaptureDeviceInput(device: device), session.canAddInput(input) else { return }
        session.addInput(input)
        let output = AVCaptureMetadataOutput()
        guard session.canAddOutput(output) else { return }
        session.addOutput(output)
        output.setMetadataObjectsDelegate(self, queue: .main)
        output.metadataObjectTypes = [.qr]
        let layer = AVCaptureVideoPreviewLayer(session: session)
        layer.videoGravity = .resizeAspectFill
        view.layer.addSublayer(layer)
        preview = layer
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        preview?.frame = view.bounds
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        let s = session
        DispatchQueue.global(qos: .userInitiated).async { s.startRunning() }
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        let s = session
        DispatchQueue.global(qos: .userInitiated).async { s.stopRunning() }
    }

    func metadataOutput(_ output: AVCaptureMetadataOutput, didOutput objects: [AVMetadataObject], from connection: AVCaptureConnection) {
        guard let code = (objects.first as? AVMetadataMachineReadableCodeObject)?.stringValue else { return }
        onCode?(code)
    }
}

// MARK: - Profile

struct ProfileView: View {
    @Environment(AppModel.self) private var model
    @AppStorage("shopMode") private var shopMode = false
    @State private var copied = false

    var body: some View {
        NavigationStack {
            List {
                Section("Account") {
                    if let address = model.address {
                        Button {
                            UIPasteboard.general.string = address
                            copied = true
                        } label: {
                            HStack {
                                VStack(alignment: .leading, spacing: 4) {
                                    Text("Address").font(.caption).foregroundStyle(Color.punchMuted)
                                    Text(address).font(.footnote.monospaced()).foregroundStyle(Color.punchInk)
                                }
                                Spacer()
                                Image(systemName: copied ? "checkmark" : "doc.on.doc").foregroundStyle(Color.punchAccent)
                            }
                        }
                        .sensoryFeedback(.success, trigger: copied)
                        Link(destination: Explorer.address(address)) { Label("View on Snowtrace", systemImage: "arrow.up.right.square") }
                    }
                    LabeledContent("USDC balance", value: USDC.format(model.usdcBalance))
                    LabeledContent("Punches", value: "\(model.account?.stamps.reduce(0) { $0 + $1.balance.int } ?? 0)")
                    LabeledContent("Key", value: model.passkey?.isSecureEnclave == true ? "Secure Enclave" : "Keychain (simulator)")
                }
                Section("History") {
                    let events = model.account?.recent ?? []
                    if events.isEmpty {
                        Text("No payments or redemptions yet.").foregroundStyle(Color.punchMuted)
                    }
                    ForEach(events) { ActivityRow(activity: $0, shopName: model.shop($0.shopId.value)?.name) }
                }
                Section {
                    Button { shopMode = true } label: { Label("Switch to shop mode", systemImage: "storefront.fill") }
                }
            }
            .scrollContentBackground(.hidden)
            .background(Color.punchBackground)
            .navigationTitle("Profile")
            .toolbar { Button("Shop mode", systemImage: "storefront") { shopMode = true } }
            .refreshable { await model.refresh() }
        }
    }
}
