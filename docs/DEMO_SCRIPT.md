# Demo video script (2:30 max)

Two iPhones with Punch installed: one in shop mode, one as the customer. Screen-record both, plus Snowtrace in a browser.

| Time | Screen | Say |
|---|---|---|
| 0:00 | Customer phone, wallet full of paper cards (or the onboarding screen) | "Every coffee shop has its own stamp card or its own app, so nobody ever fills one. Punch is one card for every shop, and the payment is the punch." |
| 0:15 | Customer: "Create wallet with Face ID" | "The wallet is a key in the iPhone's Secure Enclave, behind Face ID. No seed phrase, no AVAX: a relayer pays the gas." |
| 0:35 | Shop phone: dashboard, type 2.50, "Show QR" | "The shop types the amount and shows a QR at the counter." |
| 0:50 | Customer: Scan → confirmation (2.50 USDC, +1 punch) → Face ID | "The customer scans and confirms with Face ID. Nothing to type." |
| 1:05 | "Punched!" → View on Snowtrace | "One Avalanche transaction: real Circle USDC goes straight to the shop and a punch lands on the card. The signature is checked on chain by Avalanche's secp256r1 precompile, ACP-204." |
| 1:30 | Card full → Redeem → shop sees it under "Redemptions to hand over" | "A full card is redeemed on chain; the punches are burned and the shop sees it instantly. Punches can't be bought or transferred, only earned." |
| 1:55 | Landing page, Live network section | "Everything is live on Fuji: contracts verified, every payment on the explorer." |
| 2:10 | README section 13 | "Real: contracts, test USDC, Face ID signatures, relayer, both apps. Mocked: the shops are ours, no real café has joined yet. Next: a pilot with three cafés in Kadıköy." |
