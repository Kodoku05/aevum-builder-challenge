#!/usr/bin/env bash
# PayeeGuard end-to-end demo on Aevum testnet (chain 44005).
#
# Required environment (never commit keys):
#   GUARD        PayeeGuard contract address
#   MERCHANT_KEY private key of the merchant test wallet (needs tQDAY for gas)
#   PAYER_KEY    private key of the payer test wallet (needs tQDAY + tUSD8)
# Optional:
#   RPC          default https://rpc-test.qday.info
#   PAYEE_NAME   default toko-kopi
#   AMOUNT       invoice amount in tUSD8 base units, default 25000000 (25 tUSD8)
set -euo pipefail

RPC="${RPC:-https://rpc-test.qday.info}"
TUSD8="0x456569838f1d43009A91ebA4263147Afd7233483"
PAYEE_NAME="${PAYEE_NAME:-toko-kopi}"
AMOUNT="${AMOUNT:-25000000}"
EXPLORER="https://explorer-test.qday.info"

: "${GUARD:?set GUARD to the PayeeGuard address}"
: "${MERCHANT_KEY:?set MERCHANT_KEY}"
: "${PAYER_KEY:?set PAYER_KEY}"

MERCHANT=$(cast wallet address --private-key "$MERCHANT_KEY")
PAYER=$(cast wallet address --private-key "$PAYER_KEY")
echo "Merchant: $MERCHANT"
echo "Payer:    $PAYER"
echo "PayeeGuard: $EXPLORER/address/$GUARD"

echo "== 1. Merchant registers payee name '$PAYEE_NAME' =="
cast send "$GUARD" 'registerPayee(string)' "$PAYEE_NAME" \
  --rpc-url "$RPC" --legacy --private-key "$MERCHANT_KEY" >/dev/null || echo "(already registered)"

echo "== 2. Merchant creates an invoice =="
EXPIRY=$(date -d '+1 day' +%s)
cast send "$GUARD" 'createInvoice(uint256,uint64)' "$AMOUNT" "$EXPIRY" \
  --rpc-url "$RPC" --legacy --private-key "$MERCHANT_KEY" >/dev/null
ID=$(cast call "$GUARD" 'nextInvoiceId()(uint256)' --rpc-url "$RPC")
echo "Invoice id: $ID (amount $AMOUNT base units, expires $EXPIRY)"

echo "== 3. Payer approves the exact amount =="
cast send "$TUSD8" 'approve(address,uint256)' "$GUARD" "$AMOUNT" \
  --rpc-url "$RPC" --legacy --private-key "$PAYER_KEY" >/dev/null

echo "== 4. Payer tries a WRONG payee name (must revert) =="
if cast send "$GUARD" 'payInvoice(uint256,string)' "$ID" 'nama-salah' \
    --rpc-url "$RPC" --legacy --private-key "$PAYER_KEY" >/dev/null 2>&1; then
  echo "UNEXPECTED: wrong-name payment succeeded"
  exit 1
else
  echo "Reverted as expected — funds did not move."
fi

echo "== 5. Payer confirms the right name and pays =="
TX=$(cast send "$GUARD" 'payInvoice(uint256,string)' "$ID" "$PAYEE_NAME" \
  --rpc-url "$RPC" --legacy --private-key "$PAYER_KEY" --json | python3 -c 'import json,sys; print(json.load(sys.stdin)["transactionHash"])')
echo "Payment tx: $EXPLORER/tx/$TX"

echo "== 6. Verify on-chain state =="
echo "isPaid: $(cast call "$GUARD" 'isPaid(uint256)(bool)' "$ID" --rpc-url "$RPC")"
echo "Merchant tUSD8 balance: $(cast call "$TUSD8" 'balanceOf(address)(uint256)' "$MERCHANT" --rpc-url "$RPC")"
echo "Demo complete."
