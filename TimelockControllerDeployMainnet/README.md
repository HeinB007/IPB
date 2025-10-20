# TimelockController Polygon Deployment

Deployment helpers for rolling out `IPBTimelockController.sol` to Polygon PoS mainnet.

## Parameters
- `minDelay`: `120` seconds (2 minutes)
- `proposers`: `[0xe5C01cF203Ec2880b50fe68ACD11C44682f32844]`
- `executors`: `[0xe5C01cF203Ec2880b50fe68ACD11C44682f32844]` (set `OPEN_EXECUTION = true` in the script for `[address(0)]`)
- `admin`: `address(0)`
- Deployer address: `0x3dD07fbDfF955b2706F41866577fA5e3F9974871` (Trezor)

## Script
`DeployTimelockController.s.sol` uses Foundry's broadcast flow. It defaults to the parameters above and exposes a single boolean flag `OPEN_EXECUTION` if you want to permit anyone to execute queued operations.

## Usage
1. Export your Polygon RPC endpoint in the shell: `export POLYGON_RPC_URL=https://...`
2. (Optional) Edit `OPEN_EXECUTION` to `true` if you want `[address(0)]` executors for liveness.
3. Run a dry-run against a Polygon fork to confirm constructor arguments:
   ```bash
   forge script IPB/TimelockControllerDeployMainnet/DeployTimelockController.s.sol \
     --fork-url $POLYGON_RPC_URL \
     --sender 0x3dD07fbDfF955b2706F41866577fA5e3F9974871
   ```
4. Broadcast with the Trezor (will prompt on-device for signatures):
   ```bash
   forge script IPB/TimelockControllerDeployMainnet/DeployTimelockController.s.sol \
     --rpc-url $POLYGON_RPC_URL \
     --sender 0x3dD07fbDfF955b2706F41866577fA5e3F9974871 \
     --trezor \
     --broadcast
   ```
5. Record the deployed address printed by the script and assign ownership of downstream contracts to the Timelock.

## Verification
After deployment you can verify the contract on Polygonscan using:
```bash
forge verify-contract \
  --chain-id 137 \
  --verifier blockscout \
  --verifier-url https://polygon.blockscout.com/api \
  <DEPLOYED_ADDRESS> \
  IPB/contracts/IPB_Heavy/IPBTimelockController.sol:TimelockController
```
Adjust the verification target if you prefer the official Polygonscan verifier.
