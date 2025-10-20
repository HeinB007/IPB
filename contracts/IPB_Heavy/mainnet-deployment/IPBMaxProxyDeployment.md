# IPBMax Transparent Proxy Deployment Plan (Polygon Mainnet)

This runbook covers deploying the `IPBMaxTransparentUpgradeableProxy` with a Trezor signer, verifying ownership wiring, and performing mandatory post-deployment configuration.

---

## What’s Correct
- **Flow & Wiring**
  - The proxy constructor deploys a fresh `IPBMaxProxyAdmin` and stores it in the proxy’s EIP-1967 admin slot.
  - `ProxyAdmin.owner()` must equal the Timelock controller, so upgrades are timelocked.
  - Constructor `_data` must be the ABI-encoded `IPB.initialize(initialAdmin, playerOne, feeRecipient)` call.
- **Dry-Run Expectations**
  - `proxyAdmin()` (proxy) → newly deployed `IPBMaxProxyAdmin`.
  - `admin()` (IPB state) → business admin `0x8c5aE2A8ea094203235bbe1D9fC0ACBee2cF22CD`.
  - `feeRecipient()` → `0xdC9014E2a5137A099cdBF9655A81E3eCEF31e53D`.
  - `ownerOf(1)` → Player One `0xe324C26F4bD6554062241b1f5587048e04C505FA`.
  - `version()` → `IPB_v1`.
- **Tooling**
  - `script/DeployIPBMaxProxyMainnet.s.sol` (Forge) handles deployment, logging, and ownership checks.
  - `contracts/IPB_Heavy/mainnet-deployment/deploy-ipbmax-proxy-mainnet.sh` wraps the Forge call with Trezor flags.

---

## Two Important Corrections
1. **Fees need explicit updates**  
   `initialize` sets `mergeFeeNative`, `subdivideFeeNative`, and `offerCreationFeeNative` to `0`. After deployment, the business admin **must** call `setFees` to apply `4/4/2` (native POL amounts).  
2. **Prove Timelock ownership**  
   Always record the following reads immediately after deployment:
   ```bash
   cast call <proxy> "proxyAdmin()(address)"
   cast call <proxyAdmin> "owner()(address)"
   ```
   The second call must return the Timelock `0xf382df26DC2B6Abda1356e710B86c6AF66c5aE05`.

---

## Deployment Steps (Trezor)
1. **Pre-flight checks**
   ```bash
   # Ensure logic code exists
   cast code 0x835521b19106FA34853E102573fe23c01f678c3A | wc -c

   # Ensure fee recipient is EOA
   cast code 0xdC9014E2a5137A099cdBF9655A81E3eCEF31e53D

   # Confirm deployer derivation on Trezor
   cast wallet trezor list --derivation "m/44'/60'/0'/0/0"
   ```
2. **Dry run**
   ```bash
   cd IPB
   forge script script/DeployIPBMaxProxyMainnet.s.sol \
     --fork-url $POLYGON_MAINNET_RPC_URL \
     --chain 137 \
     --sender 0x3dD07fbDfF955b2706F41866577fA5e3F9974871
   ```
3. **Broadcast with Trezor (records will land in `broadcast/.../run-latest.json`)**
   ```bash
   ./contracts/IPB_Heavy/mainnet-deployment/deploy-ipbmax-proxy-mainnet.sh
   ```

---

## Mandatory Post-Deploy Actions
1. **Capture addresses and ownership**
   ```bash
   export PROXY=<OUTPUT_FROM_SCRIPT>
   export ADMIN=$(cast call $PROXY "proxyAdmin()(address)")
   cast call $ADMIN "owner()(address)"          # Should be Timelock
   cast call $PROXY "currentImplementation()(address)"  # Should be logic 0x8355...c3A
   ```
2. **Apply fee schedule (Business Admin `0x8c5a…22CD`)**
   ```bash
   cast send $PROXY \
     "setFees(uint16,uint16,uint256,uint256,uint256,uint256,uint256,uint256,uint256)" \
     200 200 \
     $(cast to-wei 4 ether) \
     $(cast to-wei 4 ether) \
     $(cast to-wei 2 ether) \
     $(cast to-wei 1 ether) \
     $(cast to-wei 0.2 ether) \
     $(cast to-wei 1 ether) \
     $(cast to-wei 1 ether) \
     --from 0x8c5aE2A8ea094203235bbe1D9fC0ACBee2cF22CD \
     --rpc-url $POLYGON_MAINNET_RPC_URL

   # Verify values
   cast call $PROXY "mergeFeeNative()(uint256)"
   cast call $PROXY "subdivideFeeNative()(uint256)"
   cast call $PROXY "offerCreationFeeNative()(uint256)"
   ```
3. **Set media update admin**
   ```bash
   cast send $PROXY \
     "setMediaUpdateAdmin(address)" \
     0x8c0Ae8E42443a778c90EC9df2673Fe89f50babD7 \
     --from 0x8c5aE2A8ea094203235bbe1D9fC0ACBee2cF22CD \
     --rpc-url $POLYGON_MAINNET_RPC_URL
   ```
4. **Optional smoke test**
   ```bash
   cast send $PROXY --value 1 --rpc-url $POLYGON_MAINNET_RPC_URL
   cast call $PROXY "credits(address)" 0xdC9014E2a5137A099cdBF9655A81E3eCEF31e53D
   ```

---

## Polygonscan Verification (Foundry)
You can automate both with:
```bash
cd contracts/IPB_Heavy/mainnet-deployment
PROXY=<proxy-address> PROXY_ADMIN=<proxy-admin-address> ./verify-ipbmax-proxy-mainnet.sh
```
or run the commands manually if you need custom constructor args:

1. **Proxy (3 constructor args)**
    ```bash
    forge verify-contract \
      --chain 137 \
      --watch \
      $PROXY \
      IPBMaxTransparentUpgradeableProxy \
      $(cast abi-encode "constructor(address,address,bytes)" \
          0x835521b19106FA34853E102573fe23c01f678c3A \
          0xf382df26DC2B6Abda1356e710B86c6AF66c5aE05 \
          0xc0c53b8b0000000000000000000000008c5ae2a8ea094203235bbe1d9fc0acbee2cf22cd000000000000000000000000e324c26f4bd6554062241b1f5587048e04c505fa000000000000000000000000dc9014e2a5137a099cdbf9655a81e3ecef31e53d)
    ```
2. **ProxyAdmin**
    ```bash
    forge verify-contract \
      --chain 137 \
      --watch \
      $ADMIN \
      IPBMaxProxyAdmin \
      $(cast abi-encode "constructor(address)" 0xf382df26DC2B6Abda1356e710B86c6AF66c5aE05)
    ```
3. **Implementation (if not already verified)**
   ```bash
   forge verify-contract \
     --chain 137 \
     --watch \
     0x835521b19106FA34853E102573fe23c01f678c3A \
     IPB \
     --constructor-args 0x
   ```

Record verification URLs in `DEPLOYMENT_TEST_RESULTS.md`.

---

## Artifacts to Persist
- Transaction hash, block number, proxy address, proxy admin address.
- Initializer calldata (`cast calldata ...` output).
- Post-deployment readouts above (admin, fee recipient, ownerOf(1), version, getMinDelay).
- Screenshots or CLI output confirming fee updates and media admin.

---

## Appendix
- `cast calldata "initialize(address,address,address)" 0x8c5aE2A8ea094203235bbe1D9fC0ACBee2cF22CD 0xe324C26F4bD6554062241b1f5587048e04C505FA 0xdC9014E2a5137A099cdBF9655A81E3eCEF31e53D`
  ```
  0xc0c53b8b0000000000000000000000008c5ae2a8ea094203235bbe1d9fc0acbee2cf22cd000000000000000000000000e324c26f4bd6554062241b1f5587048e04c505fa000000000000000000000000dc9014e2a5137a099cdbf9655a81e3ecef31e53d
  ```
- Foundry dry-run output lives in `broadcast/DeployIPBMaxProxyMainnet.s.sol/137/dry-run/`.
