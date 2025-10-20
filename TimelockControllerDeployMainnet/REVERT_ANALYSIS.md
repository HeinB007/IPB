# TimelockController Transaction Revert Analysis

## Transaction Details

**Contract Address**: `0xf382df26DC2B6Abda1356e710B86c6AF66c5aE05`
**Function Called**: `updateDelay(uint256)`
**Parameter**: `400` (0x0190 in hex) - 400 seconds
**Caller**: Gnosis Safe Multisig
**Result**: ❌ **REVERTED**

---

## Root Cause

The transaction reverted due to a **critical security requirement** in the `updateDelay()` function:

```solidity
function updateDelay(uint256 newDelay) external virtual {
    address sender = _msgSender();
    if (sender != address(this)) {
        revert TimelockUnauthorizedCaller(sender);
    }
    emit MinDelayChange(_minDelay, newDelay);
    _minDelay = newDelay;
}
```

**Line 450-451**: The function **ONLY** allows the timelock contract to call itself (`sender != address(this)`).

### Why This Security Exists

This is a core security feature of timelock controllers:
- Prevents anyone (even admins/multisigs) from bypassing the timelock delay
- Ensures all governance changes go through the transparent, time-delayed process
- Forces the timelock to execute operations against itself, creating an audit trail

---

## What Went Wrong

Your Gnosis Safe tried to **directly call** `updateDelay()`:

```
Gnosis Safe → TimelockController.updateDelay(400)
              ❌ REVERT: TimelockUnauthorizedCaller
```

The check failed because `_msgSender()` was the Gnosis Safe address, not the timelock contract's own address.

---

## Correct Workflow: Two-Step Timelock Process

To update the delay, you must use the **schedule → execute** pattern:

### Step 1: Schedule the Operation

The Gnosis Safe (with PROPOSER_ROLE) calls:

```solidity
schedule(
    target: 0xf382df26DC2B6Abda1356e710B86c6AF66c5aE05,  // timelock itself
    value: 0,
    data: 0x64d623530000000000000000000000000000000000000000000000000000000000000190,  // updateDelay(400)
    predecessor: 0x0000000000000000000000000000000000000000000000000000000000000000,
    salt: 0x0000000000000000000000000000000000000000000000000000000000000000,
    delay: <current_minDelay>  // Must meet minimum delay requirement
)
```

This creates an operation with a unique ID and schedules it for execution after the delay period.

### Step 2: Wait for Delay Period

After scheduling, wait for the `delay` period to pass. The operation state transitions:
- Initially: `Waiting`
- After delay: `Ready`

You can check the operation status:
```solidity
getOperationState(operationId) // Returns Ready when executable
```

### Step 3: Execute the Operation

Anyone with EXECUTOR_ROLE (or if EXECUTOR_ROLE is granted to `address(0)`) calls:

```solidity
execute(
    target: 0xf382df26DC2B6Abda1356e710B86c6AF66c5aE05,
    value: 0,
    data: 0x64d623530000000000000000000000000000000000000000000000000000000000000190,
    predecessor: 0x0000000000000000000000000000000000000000000000000000000000000000,
    salt: 0x0000000000000000000000000000000000000000000000000000000000000000
)
```

**Internally**, the timelock contract calls itself:
```
TimelockController.execute() → TimelockController.updateDelay(400)
                                ✅ SUCCESS: sender is address(this)
```

---

## Step-by-Step Instructions for Gnosis Safe

### Preparation

1. **Verify Roles**:
   ```solidity
   hasRole(PROPOSER_ROLE, <gnosis_safe_address>) // Must be true
   hasRole(EXECUTOR_ROLE, <gnosis_safe_address>) // Or executor is address(0)
   ```

2. **Get Current Delay**:
   ```solidity
   getMinDelay() // Returns current minimum delay in seconds
   ```

### Transaction 1: Schedule Operation

**To**: `0xf382df26DC2B6Abda1356e710B86c6AF66c5aE05` (TimelockController)
**Value**: `0`
**Data**: Encoded call to `schedule()`

Using `cast` to encode:
```bash
cast calldata "schedule(address,uint256,bytes,bytes32,bytes32,uint256)" \
  "0xf382df26DC2B6Abda1356e710B86c6AF66c5aE05" \
  "0" \
  "0x64d623530000000000000000000000000000000000000000000000000000000000000190" \
  "0x0000000000000000000000000000000000000000000000000000000000000000" \
  "0x0000000000000000000000000000000000000000000000000000000000000000" \
  "<current_minDelay>"
```

**Result**: Operation scheduled with ID. Note the operation ID from events.

### Transaction 2: Execute Operation (After Delay)

**Wait**: Until delay period expires

**To**: `0xf382df26DC2B6Abda1356e710B86c6AF66c5aE05` (TimelockController)
**Value**: `0`
**Data**: Encoded call to `execute()`

Using `cast` to encode:
```bash
cast calldata "execute(address,uint256,bytes,bytes32,bytes32)" \
  "0xf382df26DC2B6Abda1356e710B86c6AF66c5aE05" \
  "0" \
  "0x64d623530000000000000000000000000000000000000000000000000000000000000190" \
  "0x0000000000000000000000000000000000000000000000000000000000000000" \
  "0x0000000000000000000000000000000000000000000000000000000000000000"
```

**Result**: Delay updated to 400 seconds ✅

---

## Calculating Operation ID

To track your operation and verify it's ready:

```solidity
bytes32 operationId = hashOperation(
    target: 0xf382df26DC2B6Abda1356e710B86c6AF66c5aE05,
    value: 0,
    data: 0x64d623530000000000000000000000000000000000000000000000000000000000000190,
    predecessor: 0x0000000000000000000000000000000000000000000000000000000000000000,
    salt: 0x0000000000000000000000000000000000000000000000000000000000000000
)
```

Or using `cast`:
```bash
cast keccak $(cast abi-encode "f(address,uint256,bytes,bytes32,bytes32)" \
  "0xf382df26DC2B6Abda1356e710B86c6AF66c5aE05" \
  "0" \
  "0x64d623530000000000000000000000000000000000000000000000000000000000000190" \
  "0x0000000000000000000000000000000000000000000000000000000000000000" \
  "0x0000000000000000000000000000000000000000000000000000000000000000")
```

---

## Key Takeaways

1. ❌ **Never call `updateDelay()` directly** - it will always revert unless called by the timelock itself
2. ✅ **Always use schedule → wait → execute** for timelock operations
3. 🔐 This security feature ensures transparent, time-delayed governance
4. ⏱️ The minimum delay protects users by giving them time to react to governance changes
5. 📝 All operations are logged via events (`CallScheduled`, `CallExecuted`)

---

## Additional Notes

### Current Configuration

Check your current timelock configuration:
```solidity
getMinDelay()                              // Current minimum delay
hasRole(PROPOSER_ROLE, <address>)         // Who can propose
hasRole(EXECUTOR_ROLE, <address>)         // Who can execute
hasRole(CANCELLER_ROLE, <address>)        // Who can cancel
hasRole(DEFAULT_ADMIN_ROLE, <address>)    // Admin role
```

### Emergency Operations

If you need to cancel a scheduled operation before it executes:
```solidity
cancel(operationId)  // Requires CANCELLER_ROLE
```

### Batch Operations

For multiple operations, use `scheduleBatch()` and `executeBatch()` to save gas and ensure atomicity.

---

**Generated**: 2025-10-10
**Contract**: OpenZeppelin TimelockController v5.4.0
**Network**: Polygon PoS Mainnet
