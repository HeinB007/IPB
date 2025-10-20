#!/bin/bash

TARGET="0x3dD07fbDfF955b2706F41866577fA5e3F9974871"

echo "🔍 Searching for exact address: $TARGET"
echo "================================================"
echo ""

for i in {0..30}; do
  printf "Index %-2d: " "$i"
  
  address=$(cast wallet address --trezor --hd-path "m/44'/60'/0'/0/$i" 2>&1)
  
  if [[ $address == 0x* ]]; then
    echo "$address"
    
    # Compare addresses (case insensitive)
    if [[ "${address,,}" == "${TARGET,,}" ]]; then
      echo ""
      echo "✅ ✅ ✅ FOUND IT! ✅ ✅ ✅"
      echo ""
      echo "Address: $address"
      echo "Index: $i"
      echo "Full HD Path: m/44'/60'/0'/0/$i"
      echo ""
      echo "Use this in your Foundry commands:"
      echo "  --trezor --hd-path \"m/44'/60'/0'/0/$i\""
      echo ""
      exit 0
    fi
  else
    echo "❌ Error: $address"
    exit 1
  fi
  
  sleep 0.3
done

echo ""
echo "❌ Address not found in indices 0-30."
echo "Checking if you're using the correct passphrase wallet..."
echo ""
echo "Things to verify:"
echo "1. Are you using the correct passphrase? (if using passphrase wallets)"
echo "2. This address might be at a higher index. Increase range to {0..50} in script."