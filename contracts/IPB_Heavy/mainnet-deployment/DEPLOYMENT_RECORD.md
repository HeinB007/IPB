# IPBMaxV1 Polygon PoS Mainnet Deployment Record

## Deployment Summary

| Parameter | Value |
|-----------|-------|
| **Deployment Date** | [UTC TIMESTAMP - TO BE FILLED] |
| **Network** | Polygon PoS Mainnet |
| **Chain ID** | 137 |
| **Deployer** | 0x3dD07fbDfF955b2706F41866577fA5e3F9974871 (Trezor Hardware Wallet) |
| **Contract Name** | IPBMaxV1 (IPB) |
| **Implementation Address** | [TO BE FILLED AFTER DEPLOYMENT] |

## Transaction Details

| Parameter | Value |
|-----------|-------|
| **Transaction Hash** | [TO BE FILLED] |
| **Block Number** | [TO BE FILLED] |
| **Block Timestamp** | [TO BE FILLED] |
| **Gas Used** | [TO BE FILLED] |
| **Gas Price** | [TO BE FILLED] |
| **Transaction Cost (POL)** | [TO BE FILLED] |
| **Polygonscan Link** | https://polygonscan.com/address/[ADDRESS] |

## Compiler Configuration

### Foundry Settings (from foundry.toml)
```toml
[profile.default]
solc_version = "0.8.28"
optimizer = true
optimizer_runs = 1
via_ir = true
code_size_limit = 32768  # 32KB (Polygon PoS limit)
extra_output = ["storageLayout"]
```

### Compilation Details

| Setting | Value |
|---------|-------|
| **Solidity Version** | 0.8.28 |
| **Optimizer** | Enabled |
| **Optimizer Runs** | 1 |
| **Via IR** | true |
| **EVM Version** | shanghai (Polygon compatible) |
| **Contract Size** | 30,825 bytes |
| **Size Percentage** | 94.14% of 32KB limit |
| **Status** | ✅ Within Polygon PoS limit |

### Build Command
```bash
forge build contracts/IPB_Heavy/IPBMaxV1.sol --via-ir --force
```

### Contract Verification Command
```bash
forge verify-contract \
  [IMPLEMENTATION_ADDRESS] \
  contracts/IPB_Heavy/IPBMaxV1.sol:IPB \
  --chain polygon \
  --compiler-version 0.8.28 \
  --optimizer-runs 1 \
  --via-ir \
  --watch
```

## Account Configuration

### Core Addresses

| Role | Address | Type | Description |
|------|---------|------|-------------|
| **Business Admin** | 0x8c5aE2A8ea094203235bbe1D9fC0ACBee2cF22CD | EOA | Contract business logic admin |
| **Media Update Admin** | 0x8c0Ae8E42443a778c90EC9df2673Fe89f50babD7 | EOA | Approves media update requests |
| **Player One (Genesis)** | 0xe324C26F4bD6554062241b1f5587048e04C505FA | EOA | Receives genesis parcel (ID #1) |
| **Fee Recipient** | 0x3dD07fbDfF955b2706F41866577fA5e3F9974871 | EOA (Trezor) | Receives all protocol fees |
| **Deployer** | 0x3dD07fbDfF955b2706F41866577fA5e3F9974871 | EOA (Trezor) | Deployed the implementation |

### Address Validation

- ✅ All addresses are valid and non-zero
- ✅ Business admin differs from deployer
- ✅ Media update admin differs from business admin
- ✅ Fee recipient is EOA (not contract)
- ✅ All addresses funded with POL for gas

## Initialization Parameters

**Note**: IPBMaxV1 uses a constructor lock (`_initVersion = type(uint8).max`). The implementation cannot be initialized directly. Initialization occurs via the TransparentUpgradeableProxy.

### initialize() Function Parameters
```solidity
function initialize(
    address initialAdmin,    // 0x8c5aE2A8ea094203235bbe1D9fC0ACBee2cF22CD
    address playerOne,       // 0xe324C26F4bD6554062241b1f5587048e04C505FA
    address _feeRecipient    // 0x3dD07fbDfF955b2706F41866577fA5e3F9974871
) external initializer
```

### Default Fee Configuration (Set in initialize())

| Fee Parameter | Value (POL) | Wei Value | Description |
|---------------|-------------|-----------|-------------|
| **mediaUpdateFeeNative** | 1.0 | 1e18 | Fee for requesting media updates |
| **saleFeeBps** | 2% | 200 bps | Percentage fee on sales |
| **rentFeeBps** | 2% | 200 bps | Percentage fee on rentals |
| **mergeFeeNative** | 4.0 | 4e18 | Flat fee for merging parcels |
| **subdivideFeeNative** | 4.0 | 4e18 | Flat fee for subdividing parcels |
| **offerCreationFeeNative** | 2.0 | 2e18 | Non-refundable fee for creating offers |
| **minFeeNative** | 0.2 | 0.2e18 | Minimum fee threshold |
| **listingFeeNative** | 1.0 | 1e18 | Non-refundable fee for listing parcels |
| **rentalProposalFeeNative** | 1.0 | 1e18 | Non-refundable fee for rental proposals |
| **maxListDuration** | 90 days | 7,776,000 sec | Maximum listing duration |
| **maxRentDays** | 365 days | 31,536,000 sec | Maximum rental period |
| **paused** | false | N/A | Contract operational status |

### System Constants (Hardcoded)

| Constant | Value | Description |
|----------|-------|-------------|
| **MAX_COORD** | 8192 | Maximum coordinate for the canvas |
| **GENESIS_TOKEN_ID** | 1 | First parcel token ID |
| **MAX_PRICE_NATIVE** | 5,000,000 POL | Maximum price for any transaction |
| **MAX_NUM_PARCELS** | 1,048,576 | Maximum possible parcels (8192/8)² |
| **MIN_PARCEL_SIZE** | 8 | Minimum parcel side length |

## Contract Architecture

### Implementation Security

| Security Feature | Status | Description |
|------------------|--------|-------------|
| **Constructor Lock** | ✅ Enabled | `_initVersion = type(uint8).max` prevents direct initialization |
| **Proxy-Only Initialization** | ✅ Required | Can only be initialized via TransparentUpgradeableProxy |
| **Reentrancy Guards** | ✅ Implemented | All state-changing functions protected |
| **Access Controls** | ✅ Implemented | Admin-only functions, EOA-only restrictions |
| **Concurrency Locks** | ✅ Implemented | User and asset locking mechanism |

### Key Functions

| Function | Operation Code | Description |
|----------|----------------|-------------|
| `exec(1, data)` | 1 | Subdivide parcel |
| `exec(3, data)` | 3 | List parcel for sale |
| `exec(4, data)` | 4 | Cancel listing |
| `exec(5, data)` | 5 | Buy listed parcel |
| `exec(6, data)` | 6 | Make offer |
| `exec(7, data)` | 7 | Cancel offer |
| `exec(8, data)` | 8 | Accept offer |
| `exec(9, data)` | 9 | Propose rental |
| `exec(10, data)` | 10 | Cancel rental proposal |
| `exec(11, data)` | 11 | Accept rental proposal |
| `exec(12, data)` | 12 | End rental |
| `exec(13, data)` | 13 | Request media update |
| `exec(15, data)` | 15 | Withdraw credits |
| `exec(21, data)` | 21 | Merge parcels |

## Deployment Process

### Pre-Deployment Steps Completed

- [x] Contract source code finalized at contracts/IPB_Heavy/IPBMaxV1.sol
- [x] Full test suite passed (unit + invariant tests)
- [x] Contract compiled with production settings
- [x] Contract size verified (30,825 bytes < 32KB)
- [x] ABI extracted to mainnet-deployment/IPBMaxV1-ABI.json
- [x] Deployment script created (script/DeployIPBMaxV1Mainnet.s.sol)
- [x] Deployer account funded with POL
- [x] Trezor hardware wallet connected and verified

### Deployment Execution

#### Command Used
```bash
forge script script/DeployIPBMaxV1Mainnet.s.sol \
  --rpc-url $POLYGON_MAINNET_RPC_URL \
  --ledger \
  --sender 0x3dD07fbDfF955b2706F41866577fA5e3F9974871 \
  --broadcast \
  --verify \
  -vvvv
```

#### Trezor Configuration
- **Derivation Path**: m/44'/60'/0'/0/0 (standard Ethereum)
- **Firmware Version**: [TO BE FILLED]
- **Trezor Model**: [TO BE FILLED]
- **Confirmation**: Hardware wallet signature required

### Post-Deployment Steps

- [ ] Implementation address recorded
- [ ] Transaction hash saved
- [ ] Contract verified on Polygonscan
- [ ] ABI saved to deployment folder
- [ ] Storage layout documented
- [ ] Deployment record updated with all values
- [ ] Frontend configuration updated
- [ ] Subgraph configuration updated

## Build Artifacts

### File Locations

| Artifact | Path |
|----------|------|
| **Source Contract** | contracts/IPB_Heavy/IPBMaxV1.sol |
| **ABI (JSON)** | contracts/IPB_Heavy/mainnet-deployment/IPBMaxV1-ABI.json |
| **Build Output** | out/IPBMaxV1.sol/IPB.json |
| **Storage Layout** | out/IPBMaxV1.sol/IPB.storageLayout.json |
| **Deployment Script** | script/DeployIPBMaxV1Mainnet.s.sol |
| **Broadcast Log** | broadcast/DeployIPBMaxV1Mainnet.s.sol/137/run-latest.json |

### ABI Export
```bash
# ABI extracted with jq
jq '.abi' out/IPBMaxV1.sol/IPB.json > contracts/IPB_Heavy/mainnet-deployment/IPBMaxV1-ABI.json

# ABI size: 2358 lines
# Contains all public/external functions, events, and errors
```

## Verification Details

### Polygonscan Verification

| Parameter | Value |
|-----------|-------|
| **Verification Status** | [TO BE FILLED] |
| **Verification Date** | [TO BE FILLED] |
| **Source Code Match** | [TO BE FILLED] |
| **Compiler Version** | v0.8.28 |
| **Optimization** | Enabled with 1 run |
| **Via IR** | Enabled |
| **Contract Standard** | ERC721 (minimal) |

### Verification Command
```bash
forge verify-contract \
  [IMPLEMENTATION_ADDRESS] \
  contracts/IPB_Heavy/IPBMaxV1.sol:IPB \
  --chain polygon \
  --compiler-version 0.8.28 \
  --optimizer-runs 1 \
  --via-ir \
  --watch \
  --etherscan-api-key $POLYGONSCAN_API_KEY
```

## Security Audit Trail

### Pre-Deployment Security Checks

- [x] No hardcoded private keys or secrets
- [x] All access control modifiers in place
- [x] Reentrancy guards on all payable/stateful functions
- [x] Integer overflow protection (Solidity 0.8.28)
- [x] No delegatecall to untrusted contracts
- [x] Proper event emissions for state changes
- [x] Constructor lock prevents implementation exploitation
- [x] EOA-only restrictions where required

### Known Limitations

1. **Transfers Disabled**: Direct ERC721 transfers blocked (by design)
2. **EOA-Only Operations**: Many functions require EOA sender (anti-bot)
3. **Pause Mechanism**: Admin can pause most operations (emergency)
4. **Upgrade Path**: Requires proxy pattern for upgrades

## Next Steps

### Immediate Post-Deployment (Day 1)

1. **Verify Contract on Polygonscan**
   - Run verification command above
   - Confirm source code matches
   - Check ABI is correct

2. **Deploy TransparentUpgradeableProxy** (if not done)
   - Use DeployIPBProxy.s.sol script
   - Point to this implementation address
   - Initialize with saved parameters

3. **Configure Media Update Admin**
   - Call `setMediaUpdateAdmin()` via proxy
   - Verify admin is set correctly

4. **Test Basic Functions**
   - Query contract name/symbol
   - Check genesis parcel creation
   - Verify admin addresses

### Week 1 Actions

1. Update frontend configuration with new addresses
2. Deploy/update subgraph with new contract address
3. Test all core operations (subdivide, merge, list, rent)
4. Monitor gas costs on mainnet
5. Set up monitoring/alerting for contract events

### Ongoing Maintenance

1. Monitor Polygonscan for contract interactions
2. Track gas costs and optimize if needed
3. Plan future upgrades if required
4. Document any issues or edge cases discovered

## Emergency Contacts

### Technical Team

| Role | Contact | Responsibilities |
|------|---------|------------------|
| **Lead Developer** | [TO BE FILLED] | Contract architecture, upgrades |
| **DevOps** | [TO BE FILLED] | Infrastructure, monitoring |
| **Security** | [TO BE FILLED] | Incident response |

### Emergency Procedures

1. **Contract Pause**: Business admin can call `setPaused(true)`
2. **Governance**: Timelock + Gnosis Safe for upgrades
3. **Rollback**: Previous implementation can be restored via proxy

## Changelog

| Date | Change | Author |
|------|--------|--------|
| 2025-10-11 | Initial deployment record created | Claude |
| [TO BE FILLED] | Contract deployed to Polygon mainnet | [Deployer] |
| [TO BE FILLED] | Contract verified on Polygonscan | [Deployer] |

## Appendix

### Reference Documentation

- **Polygon PoS Docs**: https://docs.polygon.technology/
- **Polygonscan**: https://polygonscan.com/
- **Foundry Book**: https://book.getfoundry.sh/
- **OpenZeppelin Upgrades**: https://docs.openzeppelin.com/upgrades-plugins/

### Related Deployments

- **TimelockController**: [ALREADY DEPLOYED - ADDRESS NEEDED]
- **ProxyAdmin**: [TO BE DEPLOYED]
- **TransparentUpgradeableProxy**: [TO BE DEPLOYED]
- **Gnosis Safe**: [ADDRESS NEEDED]

---

**Document Version**: 1.0
**Last Updated**: 2025-10-11
**Maintained By**: Development Team
