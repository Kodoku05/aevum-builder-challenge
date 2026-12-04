# PayeeGuard — stablecoin invoices with Confirmation of Payee on Aevum

PayeeGuard is a tUSD8 invoice payment flow for the QDay Aevum Testnet that protects
payers from the two most common stablecoin mistakes: paying the **wrong recipient**
and paying the **wrong amount**.

A merchant registers a human-readable payee name (for example `toko-kopi`) bound to
their address in the contract's own registry. Every invoice snapshots that name and an
exact amount. To pay, the payer types the payee name they expect — the contract only
settles when the typed name matches the invoice **and** the registry still maps that
name to the merchant. Invoices expire, can be cancelled by their merchant, and can be
paid at most once. The `InvoicePaid` event is the on-chain receipt.

Built for the Aevum Builder Challenge #1 (tracks: Invoice Payments, Confirmation of Payee).

## Why this design

- **Confirmation of Payee, enforced on-chain.** Bank-style "check the name before you
  pay" is usually a UI warning. Here the name check is a settlement condition: a
  mismatched name reverts and no funds move.
- **Exact amounts.** The invoice amount is fixed at creation and enforced by the
  contract, so an order cannot be marked paid with a dust payment.
- **Registry freshness.** If a merchant changes their registered name, open invoices
  under the old name stop settling (`PayeeChanged`) instead of paying a stale identity.
- **Least privilege.** The contract holds no funds, has no owner and no admin keys.
  Payers approve only the invoice amount; settlement moves funds payer → merchant in
  the same call that records the receipt.

## Architecture

```
Merchant ──registerPayee("toko-kopi")──▶ PayeeGuard registry (name → address)
Merchant ──createInvoice(amount, expiry)──▶ Invoice #id (name snapshot, exact amount)
Payer    ──approve(PayeeGuard, amount)──▶ tUSD8
Payer    ──payInvoice(id, "toko-kopi")──▶ PayeeGuard checks:
                                            status Open · not expired ·
                                            typed name == invoice name ·
                                            registry[name] == merchant
                                          └─▶ transferFrom payer → merchant (exact)
                                          └─▶ InvoicePaid event = receipt
Anyone   ──getInvoice(id) / isPaid(id)──▶ verifiable status (web/index.html)
```

## Contracts

| Contract | Network | Address |
| --- | --- | --- |
| PayeeGuard | Aevum Testnet (44005) | _deployed address + explorer link added at deploy time_ |
| tUSD8 (settlement token) | Aevum Testnet (44005) | `0x456569838f1d43009A91ebA4263147Afd7233483` |

Explorer verification is not available on Aevum yet, so the deployed commit is linked
from the submission and the source in this repository is the exact deployed code.

## Run it

Prerequisites: Foundry (`forge`, `cast`), git. No funds needed for local tests.

```bash
git clone --recursive https://github.com/Kodoku05/aevum-builder-challenge.git
cd aevum-builder-challenge/contracts

forge build
forge test --no-match-path 'test/fork/*' -vv          # unit tests (mock tUSD8)
forge test --match-path 'test/fork/*' \
  --fork-url https://rpc-test.qday.info -vv            # real tUSD8 on a local Aevum fork
```

### Deploy to Aevum Testnet

You need a test wallet with tQDAY (faucet: https://faucet.qday.info or the QDay
Discord `/faucet`). Never use a wallet holding real funds.

```bash
forge script script/Deploy.s.sol \
  --rpc-url https://rpc-test.qday.info --broadcast --legacy \
  --private-key $DEPLOYER_KEY
```

### End-to-end demo (two test wallets)

The merchant wallet needs tQDAY for gas; the payer wallet needs tQDAY + tUSD8.

```bash
export GUARD=<deployed PayeeGuard address>
export MERCHANT_KEY=<merchant test wallet key>
export PAYER_KEY=<payer test wallet key>
bash scripts/demo.sh
```

The demo registers the payee name, creates a 25 tUSD8 invoice, shows a wrong-name
payment reverting, then settles with the correct name and verifies `isPaid` and the
merchant balance on-chain.

### Status page

Serve `web/` with any static file server (for example `python3 -m http.server -d web`)
and enter the contract address + invoice id. It reads `getInvoice` directly from the
Aevum RPC.

## On-chain evidence

Filled in at deploy time with the deployment transaction, the demo payment
transaction, and explorer links.

## Technologies

Solidity 0.8.24 (Shanghai EVM), Foundry, OpenZeppelin Contracts (SafeERC20),
tUSD8 on QDay Aevum Testnet (chain 44005), cast-based demo script, static status page.

## Limitations & roadmap

- Names are first-come-first-served in this demo registry; production would need a
  dispute/verification process for well-known names.
- One name per address; a merchant who renames invalidates their open invoices by
  design (payers are protected, merchants re-issue).
- Next steps: EIP-3009 gasless payment path (payer signs, relayer submits), payment
  links/QR payloads carrying the invoice id + expected payee name, and per-payer
  spend caps for agent wallets.

## License

MIT — see `LICENSE`. Third-party code and licenses are listed in `NOTICE.md`.
