Todo


Update all tests to work on the current version 
Have a test reviewer analyze all tests for efficacy and see if additional tests are warranted
Fix all issues found in GPT5 audit
Audit Timelock , proxy Admin , proxy and implementation contracts and fix 



Go over all contract issues the 1 open and the 80 on pc and gpt’s list.

Understand what the uri code is for and find a way to tag the context better like 

Complete Transparent proxy , Timelock controller 

Centralize all ipb files

Update w updateMedia
Update contract with events from subgraph 

See if all tests are impartial

Implement fees for all actions

implement mediaChange function and its address that can be changed by admin , propose Approve pattern
it should store the hash and I shd insure that I can decode the hash on the fornt end

implement the parcelCounter.




Implement the transparent proxy pattern

Complete testlist

Create final list of invariants and write tests

Go over 80 vulns see if they apply

Done:
Implement subgraph compatibility so all events -Done 1 todo added to subgraph
Create local version of POL -not needed
Implement POL  Done for real this time Done for real
Implement MediaUpdate -Done




















































Possible:
Here are the issues I found, grouped by impact area. Each item includes a short recommendation.

Denial of service (DoS) / asset lock

Units bug on maxRentDays enables near-infinite rentals

Problem: maxRentDays is set to 365 days (seconds), but compared to daysCount which is a count of days. This lets renters propose daysCount up to ~31,536,000 (≈86M years at 1 day units), pass the check, and if the owner accepts, the parcel is locked for an absurd duration.
Impact: Severe asset lock; a single accepted proposal can effectively freeze an asset for decades/millennia (depending on UI/user vigilance).
Recommendation: Store and compare maxRentDays in consistent units. Either set maxRentDays = 365 (not 365 days) and keep daysCount as “days,” or rename to maxRentDurationSeconds and compare durationSeconds = daysCount * 1 days against it.
Pause gating traps user escrow and rented assets

Problem: notPaused(op) only allows op=4 (cancel listing) and op=15 (withdraw credits) during pause. CancelOffer (op=7), CancelRentProposal (op=10), and EndRental (op=12) are disallowed.
Impact: During a pause, users cannot cancel offers/rent proposals to reclaim funds, and cannot end rentals (even expired). That’s a DoS of funds and/or asset state.
Recommendation: Treat op=7 (cancel offer), op=10 (cancel rent proposal), and op=12 (end rental) as safe ops in notPaused, since they only clean state or release user control without external calls.
Funds loss / bricking

Hard-coded DAI address is chain-specific

Problem: DAI is hard-coded to mainnet (0x6B17…). On other networks this may be an EOA or a malicious contract. Calls can revert (bricking flows) or behave unexpectedly.
Impact: On non-mainnet deployments, all money flows that touch DAI may revert or be unsafe; in the worst case, a malicious token could attempt reentrancy or false returns.
Recommendation: Make the token address a constructor parameter (immutable), validate token.code.length > 0, and use SafeERC20 (safeTransfer/safeTransferFrom) to tolerate non-standard tokens.
Raw IERC20 usage (transfer/transferFrom returns bool) without SafeERC20

Problem: Direct ERC20 calls assume correct boolean returns. Many tokens are non-standard; errors can brick withdrawals or payments.
Impact: Potential stuck funds if token misbehaves (especially off-mainnet or if you ever allow a different token).
Recommendation: Use OpenZeppelin SafeERC20 for all ERC20 interactions. Optionally add a sanity check that the token indeed behaves like DAI (e.g., name/symbol/decimals) on deployment.
State corruption / logic inconsistencies

Off-by-one on listing expiry check allows last-second purchase of “expired” listing

Problem: _buyListed uses p.listExpiry < block.timestamp to reject, while _clearIfExpiredListing and other places treat expiry at <= block.timestamp as expired. Result: a listing expiring at time T can still be bought at exactly T.
Impact: Inconsistent expiry semantics; buyers can purchase at the boundary time where UI might consider it expired.
Recommendation: In _buyListed, change to if (p.listExpiry != 0 && p.listExpiry <= block.timestamp) revert ListingExpired(); so the contract is consistent across the codebase.
Minor: _clearIfExpiredListing does not update lastUpdated

Problem: When auto-clearing expired listings, lastUpdated is not refreshed.
Impact: Off-chain consumers relying on lastUpdated can get stale timestamps.
Recommendation: Set p.lastUpdated = uint64(block.timestamp) in _clearIfExpiredListing.
Geometric integrity

No exploitable geometry bugs found
The subdivision checks enforce square and power-of-two; merging enforces 2x2 adjacency and canonical grid alignment. I could not find a path to corrupt geometry given these checks. Keep the NotOnCanonicalGrid check—it’s important.
Concurrency/locking observations (not exploitable in current design)

Only the first token (a) is asset-locked during merge
Problem: _mergeParcels locks only a. Another transaction could try conflicting operations on b/c/d in a separate block.
Impact: Not an intra-tx vulnerability because Ethereum executes txs atomically; conflicting txs will just revert based on ordering. Still, locking all four IDs would be more self-documenting and defensive.
Recommendation: Optionally extend withLock to lock all four IDs in merge for symmetry and clearer intent.
Summary of recommended changes

Fix maxRentDays units: use pure day count (365), not 365 days; or compare seconds to seconds.
Expand safe ops during pause to include: cancel offer (7), cancel rent proposal (10), end rental (12).
Parameterize DAI address per deployment, assert token.code.length > 0, and switch to SafeERC20.
Make listing expiry check in _buyListed use <= to align with the rest of the code.
Update lastUpdated in _clearIfExpiredListing.
Optionally lock all four token IDs in merge.
If you want, I can produce a small patch diff for the key fixes (units, pause gating, SafeERC20, off-by-one).

No file chosenNo file chosen
ok I will fix that , now look for ways that could lead to state corruption or contract bricking

Great — focusing specifically on state-corruption and bricking vectors (beyond the items you already plan to fix), here’s what still needs attention and why.

ERC20 trust can desync credits from actual DAI (unbacked credits) — can brick withdrawals system-wide
Issue: The contract assumes transfer/transferFrom truthfully move DAI when they return true. If the “DAI” at DAI address is non-standard or malicious (e.g., returns true without transferring), you create credits without backing funds in these flows:
_buyListed: credits seller and fee, transfers NFT, then attempts pull. If token “lies,” state commits and credits are unbacked.
_mergeParcels/_subdivideParcel: fee is credited before the pull. A lying token yields unbacked credits for the feeRecipient.
Offers/rents rely on prior _pullDAI; if those pulls lie, accept/credit creates unbacked credits.
Impact: credits > actual DAI balance. Withdrawals revert (DAI transfer fails), effectively bricking withdrawals for users and fees. NFT ownership state would already have changed, so you get permanent accounting corruption and stuck funds.
Recommendation:
Enforce DAI invariants: check that token.code.length > 0 and that it’s actually the canonical DAI on the target chain at deployment time.
Use SafeERC20 and verify balance deltas for every transfer to confirm funds actually moved: balBefore = dai.balanceOf(address(this)); transferFrom(...); require(dai.balanceOf(address(this)) == balBefore + amount).
Keep CEI: do not finalize state until the balance delta check passes.
2. Subdivide does not enforce canonical-grid alignment for the parent parcel

Issue: _precheckSubdivide enforces square and power-of-two but not that (x1, y1) are aligned to w (the parcel’s width). Today this is implicitly true from genesis, but if a future bug or admin action ever introduced a misaligned parcel, subdivision would propagate misalignment indefinitely, making those trees impossible to merge back (since merges require canonical alignment).
Impact: long-lived geometry corruption that can’t be repaired via merge; can fragment the grid.
Recommendation: In _precheckSubdivide also require:
require((x1 & (w - 1)) == 0 && (y1 & (w - 1)) == 0, NotOnCanonicalGrid()); This makes the invariant explicit and future-proof.
3. Listing expiry boundary remains inconsistent unless fixed everywhere

Issue: You already plan to fix _buyListed to treat expiry as <= now is expired. Make sure all places use the same boundary semantics:
_clearIfExpiredListing uses <=.
_buyListed should use <= (as you plan).
Keep offers and rent expiry logic consistent (both use “active if expiry > now”). List expiry should be treated uniformly to avoid “zombie” states at boundary.
Impact: Inconsistent states around the boundary can confuse off-chain systems and lead to unexpected buys on “expired” listings right at the boundary.
Recommendation: Standardize “expired if expiry <= block.timestamp” across all flows and document it.
4. Auto-cleanup paths should update lastUpdated

Issue: _clearIfExpiredListing resets state but doesn’t bump lastUpdated.
Impact: Off-chain indexers relying on lastUpdated for cache invalidation can miss the state transition, leading to stale state.
Recommendation: Set p.lastUpdated = uint64(block.timestamp) in _clearIfExpiredListing.
5. Merge only locks the first token; other three can be manipulated by separate txs before/after

Issue: _mergeParcels uses withLock(a, 21) locking only a. While EVM ensures per-tx atomicity, between txs a different actor can alter b/c/d (e.g., cancel a listing) just before your merge tx executes, making ordering-dependent reverts more frequent and unpredictable.
Impact: Operational fragility. Not a correctness break in a single tx, but can cause user-facing failures and confusing partial intent in mempool games.
Recommendation: Optionally also lock b/c/d (reject if they’re asset-locked) to make intent explicit and reduce cross-tx races.
6. Rejection on large rent durations can still brick accept paths if you don’t sanitize inputs pre-accept

Issue: Even after you fix the units bug, extremely large daysCount near the cap can still cause p.rentalExpiry computation to overflow uint64 (Solidity 0.8 reverts). The accept would revert, but the proposal remains unless cleaned up.
Impact: Owner can be unable to accept a “top” rent proposal until it’s canceled or expired; ops may appear stuck from a UX standpoint.
Recommendation: In _proposeRent, compute the final expiry moments and reject proposals that would overflow p.rentalExpiry up front:
require(block.timestamp + daysCount * 1 days <= type(uint64).max)
Or clamp maxRentDays so that addition can never overflow uint64.
7. Bricking due to paused-mode coverage (ensure you include cancel/cleanup ops)

Issue: If pause is engaged and you do not allow all cleanup ops (cancelOffer, cancelRentProposal, endRentalIfExpired, withdrawCredits), users can be stuck with funds or assets frozen until unpause.
Impact: Operational bricking during pause. Even if intended, it’s often unacceptable in emergencies.
Recommendation: As you said you’ll expand safe ops, ensure at minimum: cancel offer, cancel rent proposal, end rental (expired), withdraw credits are callable when paused.
8. Defensive coding for offer/rent overwrite to avoid transient inconsistencies if you ever refactor

Issue: In _makeOffer/_proposeRent you overwrite storage and then pull funds. Reverts currently roll everything back, so it’s safe. But future refactors or external calls inserted before _pullDAI could accidentally persist a partially-updated state.
Impact: Hard-to-detect state corruption introduced by future changes.
Recommendation: Keep a strict pattern: pull funds first; then update storage; then emit. If you must refund the previous escrow first, do it, but then pull the new funds before writing the new Offer/RentProposal. Or wrap both “refund previous” and “set new + pull” in a way that reverts if pull fails.
9. Fee recipient set to an address that cannot withdraw effectively “burns” fees and can create operational issues

Issue: If feeRecipient is a contract with a broken DAI withdraw flow (or you later change it to such an address), fee credits accumulate and are unwithdrawable. This doesn’t corrupt user funds, but it’s an operational footgun.
Impact: Perceived “bricking” of fee withdrawals and accounting confusion.
Recommendation: Validate feeRecipient on update (code size check if you require EOAs) and provide an admin “sweep” or “change feeRecipient and migrate credits” function.
Hardening checklist summary

Enforce ERC20 balance-delta checks on all token in/out operations before committing state (prevents unbacked credits).
Add canonical grid alignment check to subdivide.
Standardize expiry boundary rules across the board; update lastUpdated on auto-cleanup.
Optionally lock all four IDs on merge for robustness.
Guard against uint64 overflow in rental expiry at proposal time.
Ensure paused mode includes all cleanup ops to avoid emergency bricking.
Keep CEI strictly — especially around overwriting offers/rents.
If you want, I can provide targeted diffs for items 1, 2, 3, 4, and 6 to drop into this codebase.

No file chosenNo file chosen
ok provide targeted diffs for items 1, 2, 3, 4, and 6 to drop into this codebase

Below are minimal, drop-in diffs for items 1, 2, 3, 4, and 6. They only touch the relevant functions.

Item 1: Enforce ERC20 balance-delta checks in _pullDAI and _pushDAI

Prevents unbacked credits if a token lies about transfer success.
--- a/IPB.sol
+++ b/IPB.sol
@@
function _pullDAI(address from, uint256 amount) internal {

   if (amount == 0) return;
   bool ok = IERC20(DAI).transferFrom(from, address(this), amount);
   if (!ok) revert DAI_TransferFail();
   if (amount == 0) return;
   uint256 beforeBal = IERC20(DAI).balanceOf(address(this));
   bool ok = IERC20(DAI).transferFrom(from, address(this), amount);
   if (!ok) revert DAI_TransferFail();
   uint256 afterBal = IERC20(DAI).balanceOf(address(this));
   // Require exact amount to have been received (defensive against non-standard tokens)
   if (afterBal != beforeBal + amount) revert DAI_TransferFail();
} @@
function _pushDAI(address to, uint256 amount) internal returns (bool) {
   if (amount == 0) return true;
   return IERC20(DAI).transfer(to, amount);
}
function _pushDAI(address to, uint256 amount) internal returns (bool) {
   if (amount == 0) return true;
   uint256 beforeBal = IERC20(DAI).balanceOf(address(this));
   bool ok = IERC20(DAI).transfer(to, amount);
   if (!ok) return false;
   uint256 afterBal = IERC20(DAI).balanceOf(address(this));
   // Must decrease exactly by amount; if not, treat as failure
   if (afterBal + amount != beforeBal) return false;
   return true;
}
Item 2: Enforce canonical grid alignment in _precheckSubdivide

Ensures parent parcel origin aligns to its width, preventing long-term geometry drift.
--- a/IPB.sol
+++ b/IPB.sol
@@
function _precheckSubdivide(uint256 tokenId)
internal view returns (address o, uint32 x1, uint32 y1, uint32 x2, uint32 y2, uint32 w)
{
o = ownerOf(tokenId);
if (o != msg.sender) revert NotOwner();
ParcelData memory p = parcels[tokenId];
// Only check for ACTIVE_AVAILABLE state
if (p.state != uint8(State.ACTIVE_AVAILABLE)) revert InvalidState();
if (p.tenant != address(0) || p.rentalExpiry != 0) revert InvalidState();
_validateCoords(p.x1, p.y1, p.x2, p.y2);
x1 = p.x1; y1 = p.y1; x2 = p.x2; y2 = p.y2;
w = x2 - x1;
_validateSquarePow2Min(w, y2 - y1, 16);

   // Enforce canonical grid alignment: origin must be aligned to its width
   if ((x1 & (w - 1)) != 0 || (y1 & (w - 1)) != 0) revert NotOnCanonicalGrid();
}
Item 3: Standardize listing expiry boundary in _buyListed

Treat listing as expired when listExpiry <= now, matching cleanup function.
--- a/IPB.sol
+++ b/IPB.sol
@@
function _buyListed(uint256 tokenId, uint120 maxPrice, uint256 deadline) internal withLock(tokenId, 5) {
if (block.timestamp > deadline) revert TransactionExpired();
address seller = ownerOf(tokenId);
if (seller == msg.sender) revert Unauthorized();

     ParcelData storage p = parcels[tokenId];
     if (p.listPrice > maxPrice) revert PriceTooHigh();
     if (p.state != uint8(State.ACTIVE_LISTED)) revert NotListed();
   if (p.listExpiry != 0 && p.listExpiry < block.timestamp) revert ListingExpired();
   if (p.listExpiry != 0 && p.listExpiry <= block.timestamp) revert ListingExpired();
   address buyer = msg.sender;
   uint256 price = uint256(p.listPrice);
Item 4: Update lastUpdated in _clearIfExpiredListing

Keeps indexers in sync when auto-cleanups happen.
--- a/IPB.sol
+++ b/IPB.sol
@@
function _clearIfExpiredListing(uint256 tokenId) internal {
ParcelData storage p = parcels[tokenId];
if (p.state == uint8(State.ACTIVE_LISTED) && p.listExpiry > 0 && p.listExpiry <= block.timestamp) {
p.state = uint8(State.ACTIVE_AVAILABLE);
p.listPrice = 0;
p.listExpiry = 0;

       p.lastUpdated = uint64(block.timestamp);
       emit ListingCancelled(tokenId);
   }
}
Item 6: Guard against uint64 overflow of rentalExpiry

Check at proposal time and at acceptance time.
--- a/IPB.sol
+++ b/IPB.sol
@@
function _proposeRent(uint256 tokenId, uint128 dailyRate, uint64 daysCount, uint64 expiry, uint256 deadline) internal withLock(tokenId, 9) {
if (block.timestamp > deadline) revert TransactionExpired();
if (ownerOf(tokenId) == msg.sender) revert Unauthorized();

     _clearIfExpiredListing(tokenId);
     if (daysCount == 0 || daysCount > maxRentDays) revert InvalidParam();
     if (expiry <= block.timestamp + 60) revert InvalidParam();
   // Ensure that even if accepted immediately, the computed rentalExpiry fits into uint64
   {
       uint256 endTs = block.timestamp + uint256(daysCount) * 1 days;
       if (endTs > type(uint64).max) revert InvalidParam();
   }
   ParcelData storage p = parcels[tokenId];
   if (p.state != uint8(State.ACTIVE_AVAILABLE)) revert InvalidState();
   uint256 total = uint256(dailyRate) * uint256(daysCount);
   if (total > MAX_PRICE_DAI) revert PriceTooHigh();
@@
function _acceptRentProposal(uint256 tokenId, uint256 deadline) internal withLock(tokenId, 11) {
if (block.timestamp > deadline) revert TransactionExpired();
address o = ownerOf(tokenId);
if (o != msg.sender) revert NotOwner();

     ParcelData storage p = parcels[tokenId];
     if (p.state != uint8(State.ACTIVE_AVAILABLE)) {
         revert InvalidState();
     }
     RentProposal storage rp = rentProposals[tokenId];
     if (rp.proposer == address(0)) {
         revert NoActiveRentProposal();
     }
     if (rp.expiry <= block.timestamp) {
         revert RentExpired();
     }
   // Re-validate that the resulting rentalExpiry fits in uint64 at acceptance time
   {
       uint256 endTs = block.timestamp + uint256(rp.daysCount) * 1 days;
       if (endTs > type(uint64).max) revert InvalidParam();
   }

   uint256 total = uint256(rp.totalAmount);
   uint256 fee = _calculateFinalFee(total, rentFeeBps);

   uint256 toOwner = total - fee;
   credits[o] += toOwner;
   if (fee > 0) credits[feeRecipient] += fee;
     _refundAndClearOffer(tokenId);
   p.state = uint8(State.ACTIVE_RENTED);
   p.tenant = rp.proposer;
   p.rentalExpiry = uint64(block.timestamp + (uint256(rp.daysCount) * 1 days));
   p.rentalExpiry = uint64(block.timestamp + (uint256(rp.daysCount) * 1 days));
   p.lastUpdated = uint64(block.timestamp);
   address tenant = rp.proposer;
   delete rentProposals[tokenId];
Notes

Item 1 ensures any lying/non-standard ERC20 cannot desync accounting; if the balance delta is wrong, the call reverts and the whole tx rolls back.
If you also plan to parameterize DAI per deployment, you can keep these balance-delta checks unchanged.
Item 6 includes both proposal-time and acceptance-time checks so long-lived proposals cannot later overflow on acceptance. Ensure your maxRentDays fix keeps units consistent.
No file chosenNo file chosen
Review this version of the contract against those attack vectors and give me any usefull feedback to insure we build a secure contract:

// SPDX-License-Identifier: MIT

pragma solidity ^0.8.19;



interface IERC20 {

    function transfer(address to, uint256 amount) external returns (bool);

    function transferFrom(address from,address to,uint256 amount) external returns (bool);

    function balanceOf(address account) external view returns (uint256);

    function allowance(address owner, address spender) external view returns (uint256);

}



contract IPB {

    // ========= ERC721 minimal =========

    string public constant name = "Interplanetary Billboard";

    string public constant symbol = "IPB";



    // ========= Errors =========

    error NotOwner();

    error Unauthorized();

    error Reentrancy();

    error TransfersDisabled();

    error InvalidParam();

    error InvalidState();

    error ListingExpired();

    error NotListed();

    error OfferExpired();

    error OfferTooLow();

    error NoActiveOffer();

    error RentExpired();

    error RentTooLow();

    error NoActiveRentProposal();

    error InvalidGeometry();

    error NotSquareOrPowerOfTwo();

    error TooSmallToSubdivide();

    error NotAdjacent2x2();

    error PriceTooHigh();

    error ZeroAddress();

    error POL_TransferFail();

    error POL_TransferInconsistency();

    error LockActive();

    error LockExpired();

    error InvalidLock();

    error UserLocked();

    error AssetLocked();

    error ContractPaused();

    error NotMinted();

    error ZeroAddressQuery();

    error TokenIdOverflow();

    error TransactionExpired();

    error NotOnCanonicalGrid();



    // ========= Ownership/Admin =========

    address public admin;

    modifier onlyAdmin() { if (msg.sender != admin) revert Unauthorized(); _; }



    // ========= Reentrancy guards =========

    bool private _locked;

    modifier nonReentrant() {

        if (_locked) revert Reentrancy();

        _locked = true;

        _;

        _locked = false;

    }

    

    modifier withLock(uint256 tokenId, uint8 op) {

        _lockUserAndAsset(msg.sender, tokenId, op);

        _;

        _clearSingleLock(msg.sender, tokenId);

    }

    

    modifier notPaused(uint8 op) {

        if (paused) {

            // However, certain operations are considered "safe" during pause as they:

            // 1. Return assets to base/available state without external interactions

            // 2. Allow users to regain control of trapped assets

            // 3. Enable cleanup of expired/invalid states

            bool isSafeOp = (

                op == 4  || // _cancelListing - allows users to regain control of listed assets during pause

                op == 7  || // _cancelOffer - allows users to retrieve escrowed offer funds during pause

                op == 10 || // _cancelRentProposal - allows users to retrieve escrowed rent proposal funds during pause

                op == 12 || // _endRental - allows cleanup of expired rentals during pause

                op == 15    // _withdrawCredits - allows users to withdraw available credits during pause

            );

            if (!isSafeOp) revert ContractPaused();

        }

        _;

    }



    // ========= Constants / Config =========

    uint256 public constant MAX_COORD = 8192;

    uint256 public constant GENESIS_TOKEN_ID = 1;

    uint256 public constant MAX_PRICE_POL = 1_000_000e18;

    address public constant POL = 0x0000000000000000000000000000000000001010;

    address public feeRecipient;

    uint16  public saleFeeBps;

    uint16  public rentFeeBps;

    uint16  public offerFeeBps;

    uint256 public mergeFeePOL;

    uint256 public subdivideFeePOL;

    uint256 public minFeePOL;

    uint16  public constant minParcelPrice=5;

    uint32  public constant OP_LOCK_SECS = 5 minutes;

    uint64  public maxListDuration;

    uint64  public maxRentDays;

    bool    public paused;



    // ========= ERC721 storage =========

    mapping(uint256 => address) internal _ownerOf;

    mapping(address => uint256) internal _balanceOf;



    // ========= Parcel state =========

    enum State { NONE, ACTIVE_AVAILABLE, ACTIVE_LISTED, ACTIVE_RENTED, INACTIVE_SUBDIVIDED, INACTIVE_MERGED }



    struct ParcelData {

        uint32 x1; uint32 y1; uint32 x2; uint32 y2;

        uint64 rentalExpiry; uint64 lastUpdated; address tenant;

        uint8 state; uint64 listExpiry; uint120 listPrice;

        string url;

        string mediaUrl;

        string name;

        string description;

    }

    mapping(uint256 => ParcelData) internal parcels;





    // ========= Offers / Rentals =========

    struct Offer { address buyer; uint128 amount; uint64 expiry; }

    mapping(uint256 => Offer) public offers;

    struct RentProposal { address proposer; uint128 totalAmount; uint128 dailyRate; uint64 daysCount; uint64 expiry; }

    mapping(uint256 => RentProposal) public rentProposals;



    // ========= Internal accounting (pull payments) =========

    mapping(address => uint256) public credits;



    // ========= Token ID counter =========

    uint256 public nextTokenId;



    // ========= Unified Concurrency Locks =========

    struct AssetLock {

        address holder;

        uint64 expiry;

        uint8 op;

    }

    mapping(uint256 => AssetLock) public assetLocks;

    mapping(address => uint8) public userActiveOp;



    // ========= Events =========

    event Transfer(address indexed from, address indexed to, uint256 indexed tokenId);

    event AdminTransferred(address indexed previousAdmin, address indexed newAdmin);

    event Subdivided(uint256 indexed parentId, uint256 c1, uint256 c2, uint256 c3, uint256 c4);

    event Merged(uint256 indexed parentId, uint256 a, uint256 b, uint256 c, uint256 d);

    event Listed(uint256 indexed tokenId, uint256 price, uint256 expiry);

    event ListingCancelled(uint256 indexed tokenId);

    event Purchased(uint256 indexed tokenId, address indexed seller, address indexed buyer, uint256 price, uint256 fee);

    event OfferMade(uint256 indexed tokenId, address indexed buyer, uint256 amount, uint256 fee, uint256 expiry);

    event OfferCancelled(uint256 indexed tokenId, address indexed buyer, uint256 amount);

    event OfferAccepted(uint256 indexed tokenId, address indexed seller, address indexed buyer, uint256 amount, uint256 fee);

    event RentProposed(uint256 indexed tokenId, address indexed proposer, uint256 dailyRate, uint256 daysCount, uint256 total, uint256 expiry);

    event RentCancelled(uint256 indexed tokenId, address indexed proposer, uint256 amount);

    event RentAccepted(uint256 indexed tokenId, address indexed owner, address indexed tenant, uint256 total, uint256 rentExpiry, uint256 fee);

    event RentEnded(uint256 indexed tokenId);

    event MetadataUpdated(uint256 indexed tokenId, string url, string mediaUrl, string name, string description);

    event CreditsWithdrawn(address indexed to, uint256 amount);

    event FeesUpdated(uint16 saleFeeBps, uint16 rentFeeBps, uint16 offerFeeBps, uint256 subdivideFeePOL, uint256 mergeFeePOL);

    event FeeRecipientUpdated(address indexed feeRecipient);

    event EmergencyUnlocked(uint256 indexed tokenId, uint8 fromState);

    event MinFeeUpdated(uint256 newMinFee);

    event Paused(bool isPaused);

    event DurationsUpdated(uint64 maxListDuration, uint64 maxRentDays);

    event SweepFailed(address indexed token, address indexed to, uint256 amount);



    // ========= Constructor =========

    constructor(

        address playerOne,

        address _feeRecipient

    ) {

        if (playerOne == address(0) || _feeRecipient == address(0)) revert ZeroAddress();

        admin = msg.sender;

        feeRecipient = _feeRecipient;

        minFeePOL = 20e18;

        

        maxListDuration = 90 days;

        maxRentDays = 365 days;



        _mint(playerOne, GENESIS_TOKEN_ID);

        parcels[GENESIS_TOKEN_ID] = ParcelData({

            x1: 0, y1: 0, x2: uint32(MAX_COORD), y2: uint32(MAX_COORD),

            rentalExpiry: 0, lastUpdated: uint64(block.timestamp), tenant: address(0),

            state: uint8(State.ACTIVE_AVAILABLE), listExpiry: 0, listPrice: 0,

            url: "",

            mediaUrl: "",

            name: "Genesis Parcel",

            description: "The original 8192x8192 parcel."

        });



        nextTokenId = GENESIS_TOKEN_ID + 1;

    }



    // ========= Views =========

    function ownerOf(uint256 tokenId) public view returns (address) {

        address o = _ownerOf[tokenId];

        if (o == address(0)) revert NotMinted();

        return o;

    }

    function balanceOf(address a) external view returns (uint256) {

        if (a == address(0)) revert ZeroAddressQuery();

        return _balanceOf[a];

    }



    function tokenURI(uint256 /*tokenId*/) external pure returns (string memory) { return ""; }



    function getParcel(uint256 tokenId) external view returns (

        address owner_, uint32 x1, uint32 y1, uint32 x2, uint32 y2, uint8 state,

        address tenant, uint64 rentalExpiry, uint64 lastUpdated, uint120 listPrice,

        uint64 listExpiry, string memory name_, string memory description_,

        string memory url_, string memory mediaUrl_

    ) {

        ParcelData memory p = parcels[tokenId];

        owner_ = _ownerOf[tokenId]; x1 = p.x1; y1 = p.y1; x2 = p.x2; y2 = p.y2; state = p.state;

        tenant = p.tenant; rentalExpiry = p.rentalExpiry; lastUpdated = p.lastUpdated;

        listPrice = p.listPrice; listExpiry = p.listExpiry; name_ = p.name;

        description_ = p.description; url_ = p.url; mediaUrl_ = p.mediaUrl;

    }



    // ========= Single entrypoint for all state-changing actions =========

    function exec(uint8 op, bytes calldata data) external nonReentrant notPaused(op) returns (bytes memory) {

        if (op == 1) { _subdivideParcel(abi.decode(data, (uint256)));

        } else if (op == 3) { (uint256 tokenId, uint120 price, uint64 duration, uint256 deadline) = abi.decode(data, (uint256, uint120, uint64, uint256)); _list(tokenId, price, duration, deadline);

        } else if (op == 4) { _cancelListing(abi.decode(data, (uint256)));

        } else if (op == 5) { (uint256 tokenId, uint120 maxPrice, uint256 deadline) = abi.decode(data, (uint256, uint120, uint256)); _buyListed(tokenId, maxPrice, deadline);

        } else if (op == 6) { (uint256 tokenId, uint128 amount, uint64 expiry, uint256 deadline) = abi.decode(data, (uint256, uint128, uint64, uint256)); _makeOffer(tokenId, amount, expiry, deadline);

        } else if (op == 7) { _cancelOffer(abi.decode(data, (uint256)));

        } else if (op == 8) { (uint256 tokenId, uint256 deadline) = abi.decode(data, (uint256, uint256)); _acceptOffer(tokenId, deadline);

        } else if (op == 9) { (uint256 tokenId, uint128 dailyRate, uint64 daysCount, uint64 expiry, uint256 deadline) = abi.decode(data, (uint256, uint128, uint64, uint64, uint256)); _proposeRent(tokenId, dailyRate, daysCount, expiry, deadline);

        } else if (op == 10) { _cancelRentProposal(abi.decode(data, (uint256)));

        } else if (op == 11) { (uint256 tokenId, uint256 deadline) = abi.decode(data, (uint256, uint256)); _acceptRentProposal(tokenId, deadline);

        } else if (op == 12) { _endRental(abi.decode(data, (uint256)));

        } else if (op == 13) { 

            (uint256 tokenId, string memory url_, string memory media_, string memory name_, string memory desc_) = abi.decode(data, (uint256, string, string, string, string)); 

            _updateMetadata(tokenId, url_, media_, name_, desc_);

        } else if (op == 15) { _withdrawCredits(abi.decode(data, (uint256)));

        } else if (op == 21) { (uint256 a, uint256 b, uint256 c, uint256 d) = abi.decode(data, (uint256, uint256, uint256, uint256)); _mergeParcels(a,b,c,d);

        } else { revert InvalidParam(); }

        return "";

    }



    /**

     * @notice Transfers admin privileges of the contract to a new account.

     * @dev Can only be called by the current admin. This is a critical function

     * used for the initial setup to hand over control to a multi-sig wallet.

     * @param newAdmin The address of the new admin.

     */

    function transferAdmin(address newAdmin) external onlyAdmin {

        if (newAdmin == address(0)) revert ZeroAddress();

        emit AdminTransferred(admin, newAdmin);

        admin = newAdmin;

    }



    /**

     * @notice Pauses or unpauses the contract

     * @dev Can only be called by admin. When paused, only cleanup operations are allowed.

     * @param _paused True to pause, false to unpause

     */

    function setPaused(bool _paused) external onlyAdmin {

        paused = _paused;

        emit Paused(_paused);

    }





    // ========= Subdivision: single atomic function with CEI pattern =========



    function _subdivideParcel(uint256 tokenId) internal withLock(tokenId, 1) {

        // ELEGANT FIX: Automatically clean up any stale, expired listing state

        // before proceeding with checks. This prevents unnecessary reverts and

        // saves the user from sending a separate cancel transaction.

        _clearIfExpiredListing(tokenId);



        // ================= CHECKS =================

        // Perform all validation upfront

        (address o, uint32 x1, uint32 y1, uint32 x2, uint32 y2, uint32 w) = _precheckSubdivide(tokenId);

        if (o != msg.sender) revert NotOwner();

        

        // ================= EFFECTS =================

        // Update all state atomically before external calls

        

        // Clear any lingering bids (expired AND active) before burning the token.

        _refundAndClearAllBids(tokenId);

        

        // Credit the fee recipient directly

        uint256 fee = subdivideFeePOL;

        if (fee > 0) {

            credits[feeRecipient] += fee;

        }

        

        // Mark the parent parcel as inactive and burn it

        parcels[tokenId].state = uint8(State.INACTIVE_SUBDIVIDED);

        parcels[tokenId].lastUpdated = uint64(block.timestamp);

        _burn(tokenId);

        

        // Reserve and mint the four new child parcels

        uint256 firstNewId = nextTokenId;

        if (firstNewId > type(uint256).max - 4) revert TokenIdOverflow();

        nextTokenId = firstNewId + 4;

        

        uint32 midX = x1 + (w >> 1);

        uint32 midY = y1 + (w >> 1);

        _mint(o, firstNewId);     parcels[firstNewId]     = _newParcel(x1,   y1,   midX, midY);

        _mint(o, firstNewId + 1); parcels[firstNewId + 1] = _newParcel(midX, y1,   x2,   midY);

        _mint(o, firstNewId + 2); parcels[firstNewId + 2] = _newParcel(x1,   midY, midX, y2);

        _mint(o, firstNewId + 3); parcels[firstNewId + 3] = _newParcel(midX, midY, x2,   y2);

        

        // Emit the event after state changes

        emit Subdivided(tokenId, firstNewId, firstNewId + 1, firstNewId + 2, firstNewId + 3);

        

        // ================= INTERACTIONS =================

        // External POL transfer happens last

        if (fee > 0) {

            _pullPOL(msg.sender, fee);

        }

    }



    // ========= Merge: single atomic function with CEI pattern =========



    // Lock the first parcel `a` to engage the user-level lock (userActiveOp),

    // preventing self-conflict race conditions with other operations.

    function _mergeParcels(uint256 a, uint256 b, uint256 c, uint256 d) internal withLock(a, 21) {

        uint256[4] memory ids = [a, b, c, d];

        

        // ELEGANT FIX: Atomically clean up stale listings for all four candidate

        // parcels before running the comprehensive pre-check.

        for (uint256 i = 0; i < 4; i++) {

            _clearIfExpiredListing(ids[i]);

        }



        // ================= CHECKS =================

        // Validate merge preconditions (ownership, geometry, state)

        (address o, uint32 minX, uint32 minY, uint32 w) = _precheckMerge(ids);

        if (o != msg.sender) revert NotOwner();

        

        // ================= EFFECTS =================

        // Update all state atomically before external calls

        

        // Clear any pending bids on the parcels

        for (uint256 i = 0; i < 4; i++) {

            _refundAndClearAllBids(ids[i]);

        }

        

        // Mark parcels as merged and burn them

        for (uint256 i = 0; i < 4; i++) {

            parcels[ids[i]].state = uint8(State.INACTIVE_MERGED);

            parcels[ids[i]].lastUpdated = uint64(block.timestamp);

            _burn(ids[i]);

        }

        

        // Mint new parent parcel

        if (nextTokenId == type(uint256).max) revert TokenIdOverflow();

        uint256 parentId = nextTokenId++;

        _mint(o, parentId);

        parcels[parentId] = _newParcel(minX, minY, minX + (w << 1), minY + (w << 1));

        

        // Credit fee to recipient (no pending state needed)

        uint256 fee = mergeFeePOL;

        if (fee > 0) {

            credits[feeRecipient] += fee;

        }

        

        // Emit event after state changes

        emit Merged(parentId, a, b, c, d);

        

        // ================= INTERACTIONS =================

        // External POL transfer happens last

        if (fee > 0) {

            _pullPOL(msg.sender, fee);

        }

    }



    // ========= Marketplace =========

    function _list(uint256 tokenId, uint120 price, uint64 duration, uint256 deadline) internal withLock(tokenId, 3) {

        if (block.timestamp > deadline) revert TransactionExpired();

        if (duration == 0 || duration > maxListDuration) revert InvalidParam();



        if (price == 0 || price > MAX_PRICE_POL) revert PriceTooHigh();

        address o = ownerOf(tokenId);

        if (o != msg.sender) revert NotOwner();

        ParcelData storage p = parcels[tokenId];

        if (p.state != uint8(State.ACTIVE_AVAILABLE)) revert InvalidState();

        

        uint64 expiry = uint64(block.timestamp) + duration;

        p.state = uint8(State.ACTIVE_LISTED);

        p.listPrice = price;

        p.listExpiry = expiry;

        p.lastUpdated = uint64(block.timestamp);

        emit Listed(tokenId, price, expiry);

    }



    function _cancelListing(uint256 tokenId) internal {

        ParcelData storage p = parcels[tokenId];

        address o = ownerOf(tokenId);

        bool expired = p.listExpiry != 0 && p.listExpiry <= block.timestamp;

        if (msg.sender != o && !expired) revert Unauthorized();

        if (p.state != uint8(State.ACTIVE_LISTED)) revert NotListed();

        p.state = uint8(State.ACTIVE_AVAILABLE);

        p.listPrice = 0;

        p.listExpiry = 0;

        p.lastUpdated = uint64(block.timestamp);

        emit ListingCancelled(tokenId);

    }



    function _buyListed(uint256 tokenId, uint120 maxPrice, uint256 deadline) internal withLock(tokenId, 5) {

        if (block.timestamp > deadline) revert TransactionExpired();

        address seller = ownerOf(tokenId);

        if (seller == msg.sender) revert Unauthorized();

    

        ParcelData storage p = parcels[tokenId];

        if (p.listPrice > maxPrice) revert PriceTooHigh();

        if (p.state != uint8(State.ACTIVE_LISTED)) revert NotListed();

        if (p.listExpiry != 0 && p.listExpiry <= block.timestamp) revert ListingExpired();

        address buyer = msg.sender;

        uint256 price = uint256(p.listPrice);

    

        _refundAndClearAllBids(tokenId);

            

        uint256 fee = _calculateFinalFee(price, saleFeeBps);

    

        uint256 toSeller = price - fee;

        credits[seller] += toSeller;

        if (fee > 0) credits[feeRecipient] += fee;

            

        p.state = uint8(State.ACTIVE_AVAILABLE);

        p.listPrice = 0;

        p.listExpiry = 0;

        p.lastUpdated = uint64(block.timestamp);

            

        _transfer(seller, buyer, tokenId);

        emit Purchased(tokenId, seller, buyer, price, fee);

        _pullPOL(buyer, price);

    }





function _makeOffer(uint256 tokenId, uint128 amount, uint64 expiry, uint256 deadline) internal withLock(tokenId, 6) {

        if (block.timestamp > deadline) revert TransactionExpired();

        if (ownerOf(tokenId) == msg.sender) revert Unauthorized();



        _clearIfExpiredListing(tokenId);

        if (amount == 0 || amount > MAX_PRICE_POL) revert PriceTooHigh();

        if (expiry <= block.timestamp + 60) revert InvalidParam();

        ParcelData storage p = parcels[tokenId];

        if (p.state != uint8(State.ACTIVE_AVAILABLE)) revert InvalidState();

        

        Offer storage cur = offers[tokenId];

        if (cur.buyer != address(0)) {

            if (cur.expiry > block.timestamp) {

                uint256 minNext = (uint256(cur.amount) * 105) / 100;

                if (amount < minNext) revert OfferTooLow();

            }

            _releaseEscrowToCredits(cur.buyer, cur.amount);

        }

        

        _pullPOL(msg.sender, uint256(amount));

        

        offers[tokenId] = Offer({ buyer: msg.sender, amount: amount, expiry: expiry });

        emit OfferMade(tokenId, msg.sender, amount, 0, expiry);

    }



    function _cancelOffer(uint256 tokenId) internal {

        ParcelData storage p = parcels[tokenId];

        if (p.state != uint8(State.ACTIVE_AVAILABLE) && p.state != uint8(State.ACTIVE_LISTED)) revert InvalidState();



        Offer storage cur = offers[tokenId];

        address b = cur.buyer;

        if (b == address(0)) revert NoActiveOffer();

        if (b != msg.sender && cur.expiry > block.timestamp) {

            address o = ownerOf(tokenId);

            if (msg.sender != o) revert Unauthorized();

        }

        uint128 amt = cur.amount;

        delete offers[tokenId];

        _releaseEscrowToCredits(b, amt);

        emit OfferCancelled(tokenId, b, amt);

    }



    function _acceptOffer(uint256 tokenId, uint256 deadline) internal withLock(tokenId, 8) {

        if (block.timestamp > deadline) revert TransactionExpired();

        address seller = ownerOf(tokenId);

        if (seller != msg.sender) revert NotOwner();



        ParcelData storage p = parcels[tokenId];

        if (!(p.state == uint8(State.ACTIVE_AVAILABLE) || p.state == uint8(State.ACTIVE_LISTED))) {

            revert InvalidState();

        }

        Offer storage cur = offers[tokenId];

        if (cur.buyer == address(0)) {

            revert NoActiveOffer();

        }

        if (cur.expiry <= block.timestamp) {

            revert OfferExpired();

        }

        

        if (p.state == uint8(State.ACTIVE_LISTED)) {

            p.state = uint8(State.ACTIVE_AVAILABLE);

            p.listPrice = 0;

            p.listExpiry = 0;

        }



        uint256 amount = uint256(cur.amount);

        uint256 fee = _calculateFinalFee(amount, saleFeeBps);



        uint256 toSeller = amount - fee;

        credits[seller] += toSeller;

        if (fee > 0) credits[feeRecipient] += fee;

        address buyer = cur.buyer;



        delete offers[tokenId];

        _refundAndClearRentProposal(tokenId);



        _transfer(seller, buyer, tokenId);

        parcels[tokenId].lastUpdated = uint64(block.timestamp);

        

        emit OfferAccepted(tokenId, seller, buyer, amount, fee);

    }



    // ========= Rentals =========

    function _proposeRent(uint256 tokenId, uint128 dailyRate, uint64 daysCount, uint64 expiry, uint256 deadline) internal withLock(tokenId, 9) {

        if (block.timestamp > deadline) revert TransactionExpired();

        if (ownerOf(tokenId) == msg.sender) revert Unauthorized();



        _clearIfExpiredListing(tokenId);

        if (daysCount == 0 || daysCount > maxRentDays) revert InvalidParam();



        // NEW (PRE-VALIDATION): Ensure the calculated rental expiry will not overflow uint64.

        // This calculation mimics the one in `_acceptRentProposal` to prevent proposals

        // that are impossible to accept, thus closing a denial-of-service vector.

        uint256 finalExpiry = block.timestamp + (uint256(daysCount) * 1 days);

        if (finalExpiry > type(uint64).max) revert InvalidParam();



        if (expiry <= block.timestamp + 60) revert InvalidParam();

        ParcelData storage p = parcels[tokenId];

        if (p.state != uint8(State.ACTIVE_AVAILABLE)) revert InvalidState();

        uint256 total = uint256(dailyRate) * uint256(daysCount);

        if (total > MAX_PRICE_POL) revert PriceTooHigh();

        

        RentProposal storage rp = rentProposals[tokenId];

        

        // Check for a pre-existing proposal

        if (rp.proposer != address(0)) {

            // If it's still ACTIVE, enforce the outbidding rule

            if (rp.expiry > block.timestamp) {

                uint256 minNext = (uint256(rp.totalAmount) * 105) / 100;

                if (total < minNext) revert RentTooLow();

            }

            

            // ALWAYS refund the previous proposer (active or expired) before overwriting

            _releaseEscrowToCredits(rp.proposer, rp.totalAmount);

        }

        _pullPOL(msg.sender, total);

        rentProposals[tokenId] = RentProposal({

            proposer: msg.sender, totalAmount: uint128(total),

            dailyRate: dailyRate, daysCount: daysCount, expiry: expiry

        });

        emit RentProposed(tokenId, msg.sender, dailyRate, daysCount, total, expiry);

    }



    function _cancelRentProposal(uint256 tokenId) internal {

        ParcelData storage p = parcels[tokenId];

        if (p.state != uint8(State.ACTIVE_AVAILABLE) && p.state != uint8(State.ACTIVE_LISTED)) revert InvalidState();



        RentProposal storage rp = rentProposals[tokenId];

        address pr = rp.proposer;

        if (pr == address(0)) revert NoActiveRentProposal();

        if (msg.sender != pr && rp.expiry > block.timestamp) {

            address o = ownerOf(tokenId);

            if (msg.sender != o) revert Unauthorized();

        }

        uint128 amt = rp.totalAmount;

        delete rentProposals[tokenId];

        _releaseEscrowToCredits(pr, amt);

        emit RentCancelled(tokenId, pr, amt);

    }



    function _acceptRentProposal(uint256 tokenId, uint256 deadline) internal withLock(tokenId, 11) {

        if (block.timestamp > deadline) revert TransactionExpired();

        address o = ownerOf(tokenId);

        if (o != msg.sender) revert NotOwner();



        ParcelData storage p = parcels[tokenId];

        if (p.state != uint8(State.ACTIVE_AVAILABLE)) {

            revert InvalidState();

        }

        RentProposal storage rp = rentProposals[tokenId];

        if (rp.proposer == address(0)) {

            revert NoActiveRentProposal();

        }

        if (rp.expiry <= block.timestamp) {

            revert RentExpired();

        }



        uint256 total = uint256(rp.totalAmount);

        uint256 fee = _calculateFinalFee(total, rentFeeBps);



        uint256 toOwner = total - fee;

        credits[o] += toOwner;

        if (fee > 0) credits[feeRecipient] += fee;

          _refundAndClearOffer(tokenId);

        p.state = uint8(State.ACTIVE_RENTED);

        p.tenant = rp.proposer;



        p.rentalExpiry = uint64(block.timestamp + (uint256(rp.daysCount) * 1 days));

        p.lastUpdated = uint64(block.timestamp);

        address tenant = rp.proposer;

        delete rentProposals[tokenId];

        

        emit RentAccepted(tokenId, o, tenant, total, p.rentalExpiry, fee);

    }



    function _endRental(uint256 tokenId) internal {

        ParcelData storage p = parcels[tokenId];

        if (p.state != uint8(State.ACTIVE_RENTED)) revert InvalidState();



        bool isExpired = p.rentalExpiry <= block.timestamp;



        if (isExpired) {

            // If the rental HAS expired, anyone can call this to clean up the state.

        } else {

            // If the rental has NOT expired, ONLY the tenant can end it early.

            if (msg.sender != p.tenant) revert Unauthorized();

        }

        

        p.state = uint8(State.ACTIVE_AVAILABLE);

        p.tenant = address(0);

        p.rentalExpiry = 0;

        p.lastUpdated = uint64(block.timestamp);

        emit RentEnded(tokenId);

    }



    // ========= Media / Metadata =========

    function _updateMetadata(

        uint256 tokenId,

        string memory url_,

        string memory media_,

        string memory name_,

        string memory desc_

    ) internal {

        if (bytes(url_).length > 256) revert InvalidParam();

        if (bytes(media_).length > 256) revert InvalidParam();

        if (bytes(name_).length > 128) revert InvalidParam();

        if (bytes(desc_).length > 512) revert InvalidParam();

        

        address o = ownerOf(tokenId);

        ParcelData storage p = parcels[tokenId];



        if (p.state == uint8(State.ACTIVE_RENTED)) {

            if (msg.sender != p.tenant) revert Unauthorized();

        } else {

            if (msg.sender != o) revert NotOwner();

        }

        

        p.url = url_;

        p.mediaUrl = media_;

        p.name = name_;

        p.description = desc_;

        p.lastUpdated = uint64(block.timestamp);

        

        emit MetadataUpdated(tokenId, url_, media_, name_, desc_);

    }







    function _withdrawCredits(uint256 amount) internal {

        uint256 bal = credits[msg.sender];

        if (amount == 0) amount = bal;

        if (amount == 0 || amount > bal) revert InvalidParam();

        

        credits[msg.sender] = bal - amount;

        emit CreditsWithdrawn(msg.sender, amount);



        bool success = _pushPOL(msg.sender, amount);



        if (!success) {

            revert POL_TransferFail();

        }

    }







    // ========= ERC721 transfer/approval blockers =========

    function transferFrom(address, address, uint256) external pure { revert TransfersDisabled(); }

    function safeTransferFrom(address, address, uint256) external pure { revert TransfersDisabled(); }

    function safeTransferFrom(address, address, uint256, bytes calldata) external pure { revert TransfersDisabled(); }

    function approve(address, uint256) external pure { revert TransfersDisabled(); }

    function setApprovalForAll(address, bool) external pure { revert TransfersDisabled(); }

    function getApproved(uint256) external pure returns (address) { return address(0); }

    function isApprovedForAll(address, address) external pure returns (bool) { return false; }



    // ========= Internals / Helpers =========



    /**

     * @notice Moves funds from a temporary escrow (Offer/Rent) to a user's withdrawable credits.

     * @dev This is a core accounting primitive. It signifies the end of a conditional hold on funds,

     * making them unconditionally available for withdrawal by the user. This function does NOT

     * alter the contract's total POL liability; it only re-categorizes it from an escrow

     * liability to a credits liability.

     * @param user The user whose credits are being topped up.

     * @param amount The amount to transfer from escrow to credits.

     */

    function _releaseEscrowToCredits(address user, uint256 amount) private {

        credits[user] += amount;

    }



    function _clearSingleLock(address holder, uint256 tokenId) internal {

        userActiveOp[holder] = 0;

        delete assetLocks[tokenId];

    }



    function _lockUserAndAsset(address user, uint256 tokenId, uint8 op) internal {

        if (userActiveOp[user] != 0) revert UserLocked();

        if (assetLocks[tokenId].holder != address(0)) revert AssetLocked();

        uint64 expiry = 1; // All locks are now short-lived transactional locks

        userActiveOp[user] = op;

        assetLocks[tokenId] = AssetLock(user, expiry, op);

    }





    function _newParcel(uint32 x1, uint32 y1, uint32 x2, uint32 y2) internal view returns (ParcelData memory nd) {

        nd = ParcelData({

            x1: x1, y1: y1, x2: x2, y2: y2,

            rentalExpiry: 0, lastUpdated: uint64(block.timestamp),

            tenant: address(0), state: uint8(State.ACTIVE_AVAILABLE),

            listExpiry: 0, listPrice: 0,

            url: "",

            mediaUrl: "",

            name: "",

            description: ""

        });

    }



    function _refundAndClearOffer(uint256 tokenId) internal {

        Offer storage o = offers[tokenId];

        if (o.buyer != address(0)) {

            uint128 amount = o.amount; address buyer = o.buyer;

            delete offers[tokenId];

            _releaseEscrowToCredits(buyer, amount);

            emit OfferCancelled(tokenId, buyer, amount);

        }

    }



    function _refundAndClearRentProposal(uint256 tokenId) internal {

        RentProposal storage rp = rentProposals[tokenId];

        if (rp.proposer != address(0)) {

            uint128 totalAmount = rp.totalAmount; address proposer = rp.proposer;

            delete rentProposals[tokenId];

            _releaseEscrowToCredits(proposer, totalAmount);

            emit RentCancelled(tokenId, proposer, totalAmount);

        }

    }



    function _refundAndClearAllBids(uint256 tokenId) internal {

        _refundAndClearOffer(tokenId);

        _refundAndClearRentProposal(tokenId);

    }



    function _hasActiveBids(uint256 tokenId) internal view returns (bool) {

        bool hasOffer = offers[tokenId].buyer != address(0) && offers[tokenId].expiry > block.timestamp;

        bool hasRentProposal = rentProposals[tokenId].proposer != address(0) && rentProposals[tokenId].expiry > block.timestamp;

        return hasOffer || hasRentProposal;

    }



    function _calculateFinalFee(uint256 amount, uint16 bps) internal view returns (uint256) {

        uint256 calculatedFee = (amount * bps) / 10_000;

        uint256 fee = calculatedFee > minFeePOL ? calculatedFee : minFeePOL;

        if (fee > amount) {

            fee = amount;

        }

        return fee;

    }



    function _clearIfExpiredListing(uint256 tokenId) internal {

        ParcelData storage p = parcels[tokenId];

        if (p.state == uint8(State.ACTIVE_LISTED) && p.listExpiry > 0 && p.listExpiry <= block.timestamp) {

            p.state = uint8(State.ACTIVE_AVAILABLE);

            p.listPrice = 0;

            p.listExpiry = 0;

            p.lastUpdated = uint64(block.timestamp);

            emit ListingCancelled(tokenId);

        }

    }



    function _mint(address to, uint256 tokenId) internal {

        if (to == address(0)) revert ZeroAddress();

        if (_ownerOf[tokenId] != address(0)) revert InvalidParam();

        _ownerOf[tokenId] = to;

        _balanceOf[to] += 1;

        emit Transfer(address(0), to, tokenId);

    }



    function _burn(uint256 tokenId) internal {

        address o = _ownerOf[tokenId];

        if (o == address(0)) revert InvalidParam();

        _balanceOf[o] -= 1;

        _ownerOf[tokenId] = address(0);

        emit Transfer(o, address(0), tokenId);

    }



    function _transfer(address from, address to, uint256 tokenId) internal {

        if (_ownerOf[tokenId] != from) revert InvalidParam();

        if (to == address(0)) revert ZeroAddress();

        if (from == to) return;



        _ownerOf[tokenId] = to;

        _balanceOf[from] -= 1;

        _balanceOf[to] += 1;

        emit Transfer(from, to, tokenId);

    }



    function _validateCoords(uint32 x1, uint32 y1, uint32 x2, uint32 y2) internal pure {

        if (!(x1 < x2 && y1 < y2)) revert InvalidGeometry();

        if (x2 > MAX_COORD || y2 > MAX_COORD) revert InvalidGeometry();

    }



    function _validateSquarePow2Min(uint32 w, uint32 h, uint32 minParent) internal pure {

        if (w != h) revert NotSquareOrPowerOfTwo();

        if ((w & (w - 1)) != 0) revert NotSquareOrPowerOfTwo();

        if (w < minParent) revert TooSmallToSubdivide();

    }

    

    /**

     * @dev Verifies that a parcel's origin is aligned to the canonical grid.

     * @dev A parcel is aligned if its coordinates are a multiple of its width.

     * For a power-of-two width 'w', (x % w == 0) is equivalent to (x & (w - 1) == 0).

     * This uses a single bitwise OR for a more compact bytecode representation.

     * @param x The parcel's starting x-coordinate.

     * @param y The parcel's starting y-coordinate.

     * @param w The parcel's width (must be a power of two).

     */

    function _checkCanonicalAlignment(uint32 x, uint32 y, uint32 w) internal pure {

        if (((x & (w - 1)) | (y & (w - 1))) != 0) {

            revert NotOnCanonicalGrid();

        }

    }





    function _precheckSubdivide(uint256 tokenId)

        internal view returns (address o, uint32 x1, uint32 y1, uint32 x2, uint32 y2, uint32 w)

    {

        o = ownerOf(tokenId);

        if (o != msg.sender) revert NotOwner();

        ParcelData memory p = parcels[tokenId];

        // Only check for ACTIVE_AVAILABLE state

        if (p.state != uint8(State.ACTIVE_AVAILABLE)) revert InvalidState();

        if (p.tenant != address(0) || p.rentalExpiry != 0) revert InvalidState();

        _validateCoords(p.x1, p.y1, p.x2, p.y2);

        x1 = p.x1; y1 = p.y1; x2 = p.x2; y2 = p.y2;

        w = x2 - x1;

        _validateSquarePow2Min(w, y2 - y1, 16);



        // Call the new, centralized helper function.

        _checkCanonicalAlignment(x1, y1, w);

    }



    function _precheckMerge(uint256[4] memory ids)

        internal view returns (address o, uint32 minX, uint32 minY, uint32 w)

    {

        if (ids[0]==ids[1] || ids[0]==ids[2] || ids[0]==ids[3] || ids[1]==ids[2] || ids[1]==ids[3] || ids[2]==ids[3]) {

            revert InvalidParam();

        }

        o = ownerOf(ids[0]);

        uint32 maxX = 0; uint32 maxY = 0;

        minX = type(uint32).max; minY = type(uint32).max;

        uint32 w0;

        for (uint256 i; i < 4; ) {

            uint256 id = ids[i];

            if (ownerOf(id) != o) revert NotOwner();

            ParcelData memory p = parcels[id];

            // Only check initial conditions for atomic merge

            if (p.state != uint8(State.ACTIVE_AVAILABLE)) revert InvalidState();

            if (p.tenant != address(0) || p.rentalExpiry != 0) revert InvalidState();

            _validateCoords(p.x1, p.y1, p.x2, p.y2);

            uint32 wi = p.x2 - p.x1;

            _validateSquarePow2Min(wi, p.y2 - p.y1, 8);

            if (i == 0) w0 = wi; else if (wi != w0) revert InvalidGeometry();

            if (p.x1 < minX) minX = p.x1;

            if (p.y1 < minY) minY = p.y1;

            if (p.x2 > maxX) maxX = p.x2;

            if (p.y2 > maxY) maxY = p.y2;

            unchecked { ++i; }

        }

        if (maxX - minX != w0 * 2 || maxY - minY != w0 * 2) revert NotAdjacent2x2();

        // FIX: Ensure the new parent parcel aligns with the canonical grid.

      // Its width is w0 * 2 (or w0 << 1), and its origin is (minX, minY).

       uint32 parentW = w0 << 1;



        // Call the new, centralized helper function with the parent parcel's dimensions.

        _checkCanonicalAlignment(minX, minY, parentW);

        uint8 seen;

        for (uint256 i; i < 4; ) {

            ParcelData memory p = parcels[ids[i]];

            uint32 dx = p.x1 - minX;

            uint32 dy = p.y1 - minY;

            if (dx != 0 && dx != w0) revert NotAdjacent2x2();

            if (dy != 0 && dy != w0) revert NotAdjacent2x2();

            uint8 q = uint8((dy == 0 ? 0 : 2) + (dx == 0 ? 0 : 1));

            uint8 bit = uint8(1) << q;

            if ((seen & bit) != 0) revert NotAdjacent2x2();

            seen |= bit;

            unchecked { ++i; }

        }

        if (seen != 0x0F) revert NotAdjacent2x2();

        w = w0;

    }



    function _pullPOL(address from, uint256 amount) internal {

        if (amount == 0) return;



        // 1. Get the contract's POL balance before the transfer.

        uint256 balanceBefore = IERC20(POL).balanceOf(address(this));



        // 2. Execute the transfer.

        bool ok = IERC20(POL).transferFrom(from, address(this), amount);

        if (!ok) revert POL_TransferFail();



        // 3. Get the balance after the transfer.

        uint256 balanceAfter = IERC20(POL).balanceOf(address(this));



        // 4. Verify that the amount requested was actually received.

        if (balanceAfter - balanceBefore != amount) {

            revert POL_TransferInconsistency();

        }

    }



    function _pushPOL(address to, uint256 amount) internal returns (bool) {

        if (amount == 0) return true;

        return IERC20(POL).transfer(to, amount);

    }





}

Thanks for the updated version. Here’s a focused security review against DoS, fund loss, state corruption, and geometry integrity. I’ve highlighted critical issues first, then high/medium risks, and concrete fixes.

Critical

Withdrawal can silently fail while debiting credits (fund loss)
Where: _pushPOL uses only ERC20.transfer return value and doesn’t verify the contract’s balance delta.
Risk: A non-standard/malicious token can return true without actually transferring. _withdrawCredits decrements credits then calls _pushPOL and will not revert if the token lies; the user loses credits and receives nothing. The contract retains the POL, but the user’s credits are gone. This is a direct funds-loss vector.
Fix: Mirror the strict balance delta check you implemented in _pullPOL. Example: function _pushPOL(address to, uint256 amount) internal returns (bool) { if (amount == 0) return true; uint256 beforeBal = IERC20(POL).balanceOf(address(this)); bool ok = IERC20(POL).transfer(to, amount); if (!ok) return false; uint256 afterBal = IERC20(POL).balanceOf(address(this)); if (beforeBal - afterBal != amount) return false; return true; } And in _withdrawCredits, keep reverting on false (you already do).
2. Hard-coded POL address (0x000…1010) is not a standard ERC20 and will brick flows

Where: address public constant POL = 0x…1010
Risk: On Polygon, 0x1010 is not a standard ERC20 (MATIC native token pseudo-address). transfer/transferFrom are not guaranteed to behave as ERC20. On other chains this may be an EOA or a different contract. All payment paths involving POL can revert or behave unexpectedly, effectively bricking buys, offers, rents, and withdrawals.
Fix: Make the payment token address a constructor parameter (immutable) and deploy with a well-known ERC20 (e.g., a stablecoin). Verify token.code.length > 0 in constructor. Keep the balance-delta checks to defend against non-standard tokens. If you truly want native coin, redesign flows to use msg.value and pull/credit logic for native ETH/MATIC instead of ERC20.
3. maxRentDays units bug persists (severe asset lock)

Where: maxRentDays = 365 days; compared to daysCount (a number of days)
Risk: daysCount is compared to 31,536,000 (seconds), allowing proposals up to 31,536,000 “days” (~86,400 years). Owner acceptance locks the parcel for an absurd duration. Your pre-check for uint64 overflow doesn’t prevent this.
Fix: Store maxRentDays as a day count (e.g., 365), not seconds. Or introduce maxRentDurationSeconds and compare seconds-to-seconds: // Option A: days-based maxRentDays = 365; require(daysCount > 0 && daysCount <= maxRentDays, InvalidParam()); // Option B: seconds-based uint256 durationSec = uint256(daysCount) * 1 days; require(durationSec > 0 && durationSec <= maxRentDurationSeconds, InvalidParam()); Also keep the overflow guard you added.
High

4. Payment token checks are asymmetric (strict on pull, lenient on push)

Where: _pullPOL enforces delta; _pushPOL (currently) doesn’t.
Risk: Even with a good token, leaving asymmetry is a latent risk if ever redeployed with a non-standard token.
Fix: Apply the same balance-delta check on _pushPOL (see Critical #1).
5. Escrow/credits accounting depends entirely on ERC20 correctness

Risk: If the token is upgradeable or has unexpected behaviors (rebases, transfer fee, blacklists), your balance-delta checks protect you by reverting, but that can brick operations. If you deploy with a fee-on-transfer token, your exact-delta equality will always revert.
Fix: Use a well-known, stable, non-fee, non-rebasing ERC20. Document this assumption. If you must support fee-on-transfer, you’ll need to redesign: normalize amounts to net received/paid, which is a significant change.
6. Merge concurrency locking only covers one of four parcels

Where: _mergeParcels locks only a (withLock(a, 21))
Risk: Operational DoS/race griefing. An attacker could manipulate b/c/d (e.g., try to list/cancel or engage other ops) in separate transactions between a user’s mempooled merge transaction submission and mining, leading to unexpected reverts. Not a correctness bug within a single tx, but exploitable for griefing.
Fix: Before prechecks, enforce that none of b/c/d are asset-locked by someone else; optionally extend the locking scheme to lock all four parcel IDs for the duration of the call.
Medium

7. Offer/rent overwrite CEI consistency

Where: _makeOffer, _proposeRent
Status: You moved _pullPOL before writing the new offer/proposal, which is good. You still refund the prior escrow first; if _pullPOL fails, the entire tx reverts, so the prior escrow refund rolls back. That’s correct. Keep this pattern.
8. Expiries consistency

Status: You made list expiry consistent (<= now is expired) and you update lastUpdated in cleanup. Good. Offers/rents already use “active if expiry > now.” That’s consistent.
9. Canonical grid integrity

Status: Subdivide now enforces canonical alignment; merge enforces alignment for the parent; geometry constraints look solid. No obvious path to corrupt geometry.
10. Paused-mode cleanup coverage

Status: You now allow cancel listing, cancel offer, cancel rent proposal, end rental, and withdraw credits while paused. That’s what users need to recover assets/funds during emergencies. Good.
Other suggestions and hardening

Add an emergency unlock function guarded by onlyAdmin

You already have an EmergencyUnlocked event but no function. Add an admin-only emergencyUnlock(tokenId) to reset invalid/bugged states to ACTIVE_AVAILABLE, clear tenant and expiries, and emit the event. In a real deployment, gate it with a time delay or multisig and make it callable only when paused.
Validate payment token at deploy

In constructor, require token.code.length > 0. Optionally sanity-check name/symbol/decimals via staticcalls if you want extra certainty. Prevent accidental deployment with a non-contract token.
Consider per-op deadlines everywhere funds move

You already have deadlines on key paths; keep them consistent to avoid stale mempool txs executing at surprising times.
Consider a sweep function for stuck tokens

If someone sends the payment token (or the wrong token) directly to the contract, credits won’t reflect it. A controlled sweep function can allow admin to recover wrong tokens to feeRecipient. Carefully restrict it so it cannot skim escrowed balances; keep the accounting assumption that all owed POL is tracked in credits + active escrows (which are not stored as token balances but implied by offers/rents).
Actionable patch list

Fix maxRentDays units (critical).
Add balance-delta check to _pushPOL (critical).
Parameterize payment token address in constructor and verify token.code.length > 0 (critical).
Optionally extend locking to all four parcels in merge, or at least assert that b/c/d aren’t locked (high).
Add an emergencyUnlock admin function (medium).
If you want, I can provide concrete diffs for:

Parameterizing the payment token and validation
_pushPOL balance-delta check
maxRentDays unit fix (and associated comparisons)
emergencyUnlock(tokenId) implementation
No file chosenNo file chosen
does it seem like our vulnerabilities are plateaing , what would you rate our contract overall and what would you rate it for security

Short answer

Are we plateauing? Mostly yes. The new findings are concentrated in one configuration/logic cluster (payment token + withdrawal path) and one units bug. Geometry, concurrency, CEI, and pause cleanup look solid now.
Overall rating today: 7/10
Security rating today: 6/10
With the few remaining fixes: 8–8.5/10
What’s left to fix (priority order)

Critical: Withdrawal can burn user credits if token lies
Where: _pushPOL only trusts transfer’s boolean return. If the token returns true without moving funds, _withdrawCredits will subtract credits and return success, but the user gets nothing.
Fix: Apply the same balance-delta check you used in _pullPOL. Example: function _pushPOL(address to, uint256 amount) internal returns (bool) { if (amount == 0) return true; uint256 beforeBal = IERC20(POL).balanceOf(address(this)); bool ok = IERC20(POL).transfer(to, amount); if (!ok) return false; uint256 afterBal = IERC20(POL).balanceOf(address(this)); if (beforeBal - afterBal != amount) return false; return true; } You are already reverting on false in _withdrawCredits, so this closes the loss-of-credits vector.
2. Critical: Hard-coded POL address 0x000…1010 is not a safe ERC20 target

Risk: On many chains, 0x…1010 is not a standard ERC20. Calls can revert or behave oddly, bricking flows or bypassing your checks.
Fix: Make the payment token an immutable constructor parameter; require token.code.length > 0. Keep your balance-delta checks on both pull and push. If you want native gas token instead of an ERC20, redesign to use msg.value and a withdrawal method for native coin; don’t fake it via IERC20.
3. Critical: maxRentDays units bug still present

Where: maxRentDays = 365 days; compared to daysCount (interpreted as a count of days).
Impact: daysCount <= 31,536,000 “days” is allowed (≈86k years), causing effective permanent locks if accepted.
Fix one of:
days model: maxRentDays = 365; require(daysCount > 0 && daysCount <= maxRentDays);
seconds model: require(durationSec > 0 && durationSec <= maxRentDurationSeconds), where durationSec = uint256(daysCount) * 1 days, and store a maxRentDurationSeconds parameter.
Keep your uint64 overflow guard (good).
High (grief/DoS but not fund-loss/corruption)
4) Merge locks only parcel a

Risk: Memepool race/grief: an attacker can interact with b/c/d just before your tx lands, causing your merge to revert unpredictably.
Fix: At minimum, check that b/c/d aren’t asset-locked by someone else. Ideally, extend the locking to all four IDs in the same op.
Current strengths

Geometry: Canonical grid alignment enforced on subdivide and merge; adjacency and power-of-two checks look correct.
CEI and reentrancy: All state-changing actions are behind exec(nonReentrant) and you kept external calls to the end of functions. Good.
Pause cleanup: You now allow cancel listing/offer/rent proposal, end rental, and withdraw credits while paused.
Boundary semantics: Listing expiry <= now is expired; auto-cleanup updates lastUpdated. Offers/rents use consistent “active if expiry > now”.
Additional hardening (optional but recommended)

Constructor sanity checks:
require(paymentToken.code.length > 0) to avoid EOAs.
Optionally assert transfer/transferFrom return values with a tiny test (or just rely on your balance-delta checks).
Emergency recovery:
Consider adding an onlyAdmin emergencyUnlock(tokenId) callable only when paused to reset a parcel to ACTIVE_AVAILABLE, clear tenant/expiries, and emit EmergencyUnlocked. Useful if a bug or external token breaks normal paths.
Token semantics:
Use a well-known, non-rebasing, non-fee ERC20. Your exact-delta checks will revert on fee-on-transfer or rebasing tokens, which is correct but can brick UX if the wrong token is configured.
Suggested invariant tests (pre-deploy)

ERC20 accounting:
token.balanceOf(this) == sum(credits) + sum(active offer amounts) + sum(active rent proposal amounts)
After any exec that should collect/push funds, verify the delta equals the intended amount.
ERC721:
For all minted tokens: _ownerOf[tokenId] != 0, and sum(_balanceOf) == total outstanding tokens.
Geometry:
For every subdivide/merge: children/parent coordinates form a perfect partition; no overlaps; widths remain powers of two; alignment holds.
State transitions:
No path leaves a parcel in an impossible state (e.g., ACTIVE_RENTED with tenant=0, or ACTIVE_LISTED with listPrice=0).
Reentrancy:
Fuzz with a malicious ERC20 that attempts reentrancy; ensure exec’s nonReentrant guard blocks it and no state is partially committed.
Bottom line

Yes, you’re close. Once you:
Parameterize the payment token,
Fix _pushPOL with a balance-delta check,
Correct the maxRentDays units, you’ll remove the remaining criticals. That should move you to roughly 8–8.5/10 on security for this scope.
No file chosenNo file chosen
Regarding 1,2 We are using the new POL token polygons native token and no other token it is audited it is what the whole chain relies on , we deploy to this address on the polygon network it is correct.We will fix #3, #4 Only the owner can act on their own parcels for blocking actions so a different user can not to my knowledge stop a merge from happening if you disagree show me how.We are choosing to hard code the POL token for brevity and assume trust in the polygon chain and token.Here is the updated version of the contract please review give me any feedback and rate it again:

// SPDX-License-Identifier: MIT

pragma solidity ^0.8.19;



interface IERC20 {

    function transfer(address to, uint256 amount) external returns (bool);

    function transferFrom(address from,address to,uint256 amount) external returns (bool);

    function balanceOf(address account) external view returns (uint256);

    function allowance(address owner, address spender) external view returns (uint256);

}



contract IPB {

    // ========= ERC721 minimal =========

    string public constant name = "Interplanetary Billboard";

    string public constant symbol = "IPB";



    // ========= Errors =========

    error NotOwner();

    error Unauthorized();

    error Reentrancy();

    error TransfersDisabled();

    error InvalidParam();

    error InvalidState();

    error ListingExpired();

    error NotListed();

    error OfferExpired();

    error OfferTooLow();

    error NoActiveOffer();

    error RentExpired();

    error RentTooLow();

    error NoActiveRentProposal();

    error InvalidGeometry();

    error NotSquareOrPowerOfTwo();

    error TooSmallToSubdivide();

    error NotAdjacent2x2();

    error PriceTooHigh();

    error ZeroAddress();

    error POL_TransferFail();

    error POL_TransferInconsistency();

    error LockActive();

    error LockExpired();

    error InvalidLock();

    error UserLocked();

    error AssetLocked();

    error ContractPaused();

    error NotMinted();

    error ZeroAddressQuery();

    error TokenIdOverflow();

    error TransactionExpired();

    error NotOnCanonicalGrid();



    // ========= Ownership/Admin =========

    address public admin;

    modifier onlyAdmin() { if (msg.sender != admin) revert Unauthorized(); _; }



    // ========= Reentrancy guards =========

    bool private _locked;

    modifier nonReentrant() {

        if (_locked) revert Reentrancy();

        _locked = true;

        _;

        _locked = false;

    }

    

    modifier withLock(uint256 tokenId, uint8 op) {

        _lockUserAndAsset(msg.sender, tokenId, op);

        _;

        _clearSingleLock(msg.sender, tokenId);

    }

    

    modifier notPaused(uint8 op) {

        if (paused) {

            // However, certain operations are considered "safe" during pause as they:

            // 1. Return assets to base/available state without external interactions

            // 2. Allow users to regain control of trapped assets

            // 3. Enable cleanup of expired/invalid states

            bool isSafeOp = (

                op == 4  || // _cancelListing - allows users to regain control of listed assets during pause

                op == 7  || // _cancelOffer - allows users to retrieve escrowed offer funds during pause

                op == 10 || // _cancelRentProposal - allows users to retrieve escrowed rent proposal funds during pause

                op == 12 || // _endRental - allows cleanup of expired rentals during pause

                op == 15    // _withdrawCredits - allows users to withdraw available credits during pause

            );

            if (!isSafeOp) revert ContractPaused();

        }

        _;

    }



    // ========= Constants / Config =========

    uint256 public constant MAX_COORD = 8192;

    uint256 public constant GENESIS_TOKEN_ID = 1;

    uint256 public constant MAX_PRICE_POL = 1_000_000e18;

    address public constant POL = 0x0000000000000000000000000000000000001010;

    address public feeRecipient;

    uint16  public saleFeeBps;

    uint16  public rentFeeBps;

    uint16  public offerFeeBps;

    uint256 public mergeFeePOL;

    uint256 public subdivideFeePOL;

    uint256 public minFeePOL;

    uint16  public constant minParcelPrice=5;

    uint32  public constant OP_LOCK_SECS = 5 minutes;

    uint64  public maxListDuration;

    uint64  public maxRentDays;

    bool    public paused;



    // ========= ERC721 storage =========

    mapping(uint256 => address) internal _ownerOf;

    mapping(address => uint256) internal _balanceOf;



    // ========= Parcel state =========

    enum State { NONE, ACTIVE_AVAILABLE, ACTIVE_LISTED, ACTIVE_RENTED, INACTIVE_SUBDIVIDED, INACTIVE_MERGED }



    struct ParcelData {

        uint32 x1; uint32 y1; uint32 x2; uint32 y2;

        uint64 rentalExpiry; uint64 lastUpdated; address tenant;

        uint8 state; uint64 listExpiry; uint120 listPrice;

        string url;

        string mediaUrl;

        string name;

        string description;

    }

    mapping(uint256 => ParcelData) internal parcels;





    // ========= Offers / Rentals =========

    struct Offer { address buyer; uint128 amount; uint64 expiry; }

    mapping(uint256 => Offer) public offers;

    struct RentProposal { address proposer; uint128 totalAmount; uint128 dailyRate; uint64 daysCount; uint64 expiry; }

    mapping(uint256 => RentProposal) public rentProposals;



    // ========= Internal accounting (pull payments) =========

    mapping(address => uint256) public credits;



    // ========= Token ID counter =========

    uint256 public nextTokenId;



    // ========= Unified Concurrency Locks =========

    struct AssetLock {

        address holder;

        uint64 expiry;

        uint8 op;

    }

    mapping(uint256 => AssetLock) public assetLocks;

    mapping(address => uint8) public userActiveOp;



    // ========= Events =========

    event Transfer(address indexed from, address indexed to, uint256 indexed tokenId);

    event AdminTransferred(address indexed previousAdmin, address indexed newAdmin);

    event Subdivided(uint256 indexed parentId, uint256 c1, uint256 c2, uint256 c3, uint256 c4);

    event Merged(uint256 indexed parentId, uint256 a, uint256 b, uint256 c, uint256 d);

    event Listed(uint256 indexed tokenId, uint256 price, uint256 expiry);

    event ListingCancelled(uint256 indexed tokenId);

    event Purchased(uint256 indexed tokenId, address indexed seller, address indexed buyer, uint256 price, uint256 fee);

    event OfferMade(uint256 indexed tokenId, address indexed buyer, uint256 amount, uint256 fee, uint256 expiry);

    event OfferCancelled(uint256 indexed tokenId, address indexed buyer, uint256 amount);

    event OfferAccepted(uint256 indexed tokenId, address indexed seller, address indexed buyer, uint256 amount, uint256 fee);

    event RentProposed(uint256 indexed tokenId, address indexed proposer, uint256 dailyRate, uint256 daysCount, uint256 total, uint256 expiry);

    event RentCancelled(uint256 indexed tokenId, address indexed proposer, uint256 amount);

    event RentAccepted(uint256 indexed tokenId, address indexed owner, address indexed tenant, uint256 total, uint256 rentExpiry, uint256 fee);

    event RentEnded(uint256 indexed tokenId);

    event MetadataUpdated(uint256 indexed tokenId, string url, string mediaUrl, string name, string description);

    event CreditsWithdrawn(address indexed to, uint256 amount);

    event FeesUpdated(uint16 saleFeeBps, uint16 rentFeeBps, uint16 offerFeeBps, uint256 subdivideFeePOL, uint256 mergeFeePOL);

    event FeeRecipientUpdated(address indexed feeRecipient);

    event EmergencyUnlocked(uint256 indexed tokenId, uint8 fromState);

    event MinFeeUpdated(uint256 newMinFee);

    event Paused(bool isPaused);

    event DurationsUpdated(uint64 maxListDuration, uint64 maxRentDays);

    event SweepFailed(address indexed token, address indexed to, uint256 amount);



    // ========= Constructor =========

    constructor(

        address playerOne,

        address _feeRecipient

    ) {

        if (playerOne == address(0) || _feeRecipient == address(0)) revert ZeroAddress();

        admin = msg.sender;

        feeRecipient = _feeRecipient;

        minFeePOL = 20e18;



        maxListDuration = 90 days;

        maxRentDays = 365;



        _mint(playerOne, GENESIS_TOKEN_ID);

        parcels[GENESIS_TOKEN_ID] = ParcelData({

            x1: 0, y1: 0, x2: uint32(MAX_COORD), y2: uint32(MAX_COORD),

            rentalExpiry: 0, lastUpdated: uint64(block.timestamp), tenant: address(0),

            state: uint8(State.ACTIVE_AVAILABLE), listExpiry: 0, listPrice: 0,

            url: "",

            mediaUrl: "",

            name: "Genesis Parcel",

            description: "The original 8192x8192 parcel."

        });



        nextTokenId = GENESIS_TOKEN_ID + 1;

    }



    // ========= Views =========

    function ownerOf(uint256 tokenId) public view returns (address) {

        address o = _ownerOf[tokenId];

        if (o == address(0)) revert NotMinted();

        return o;

    }

    function balanceOf(address a) external view returns (uint256) {

        if (a == address(0)) revert ZeroAddressQuery();

        return _balanceOf[a];

    }



    function tokenURI(uint256 /*tokenId*/) external pure returns (string memory) { return ""; }



    function getParcel(uint256 tokenId) external view returns (

        address owner_, uint32 x1, uint32 y1, uint32 x2, uint32 y2, uint8 state,

        address tenant, uint64 rentalExpiry, uint64 lastUpdated, uint120 listPrice,

        uint64 listExpiry, string memory name_, string memory description_,

        string memory url_, string memory mediaUrl_

    ) {

        ParcelData memory p = parcels[tokenId];

        owner_ = _ownerOf[tokenId]; x1 = p.x1; y1 = p.y1; x2 = p.x2; y2 = p.y2; state = p.state;

        tenant = p.tenant; rentalExpiry = p.rentalExpiry; lastUpdated = p.lastUpdated;

        listPrice = p.listPrice; listExpiry = p.listExpiry; name_ = p.name;

        description_ = p.description; url_ = p.url; mediaUrl_ = p.mediaUrl;

    }



    // ========= Single entrypoint for all state-changing actions =========

    function exec(uint8 op, bytes calldata data) external nonReentrant notPaused(op) returns (bytes memory) {

        if (op == 1) { _subdivideParcel(abi.decode(data, (uint256)));

        } else if (op == 3) { (uint256 tokenId, uint120 price, uint64 duration, uint256 deadline) = abi.decode(data, (uint256, uint120, uint64, uint256)); _list(tokenId, price, duration, deadline);

        } else if (op == 4) { _cancelListing(abi.decode(data, (uint256)));

        } else if (op == 5) { (uint256 tokenId, uint120 maxPrice, uint256 deadline) = abi.decode(data, (uint256, uint120, uint256)); _buyListed(tokenId, maxPrice, deadline);

        } else if (op == 6) { (uint256 tokenId, uint128 amount, uint64 expiry, uint256 deadline) = abi.decode(data, (uint256, uint128, uint64, uint256)); _makeOffer(tokenId, amount, expiry, deadline);

        } else if (op == 7) { _cancelOffer(abi.decode(data, (uint256)));

        } else if (op == 8) { (uint256 tokenId, uint256 deadline) = abi.decode(data, (uint256, uint256)); _acceptOffer(tokenId, deadline);

        } else if (op == 9) { (uint256 tokenId, uint128 dailyRate, uint64 daysCount, uint64 expiry, uint256 deadline) = abi.decode(data, (uint256, uint128, uint64, uint64, uint256)); _proposeRent(tokenId, dailyRate, daysCount, expiry, deadline);

        } else if (op == 10) { _cancelRentProposal(abi.decode(data, (uint256)));

        } else if (op == 11) { (uint256 tokenId, uint256 deadline) = abi.decode(data, (uint256, uint256)); _acceptRentProposal(tokenId, deadline);

        } else if (op == 12) { _endRental(abi.decode(data, (uint256)));

        } else if (op == 13) { 

            (uint256 tokenId, string memory url_, string memory media_, string memory name_, string memory desc_) = abi.decode(data, (uint256, string, string, string, string)); 

            _updateMetadata(tokenId, url_, media_, name_, desc_);

        } else if (op == 15) { _withdrawCredits(abi.decode(data, (uint256)));

        } else if (op == 21) { (uint256 a, uint256 b, uint256 c, uint256 d) = abi.decode(data, (uint256, uint256, uint256, uint256)); _mergeParcels(a,b,c,d);

        } else { revert InvalidParam(); }

        return "";

    }



    /**

     * @notice Transfers admin privileges of the contract to a new account.

     * @dev Can only be called by the current admin. This is a critical function

     * used for the initial setup to hand over control to a multi-sig wallet.

     * @param newAdmin The address of the new admin.

     */

    function transferAdmin(address newAdmin) external onlyAdmin {

        if (newAdmin == address(0)) revert ZeroAddress();

        emit AdminTransferred(admin, newAdmin);

        admin = newAdmin;

    }



    /**

     * @notice Pauses or unpauses the contract

     * @dev Can only be called by admin. When paused, only cleanup operations are allowed.

     * @param _paused True to pause, false to unpause

     */

    function setPaused(bool _paused) external onlyAdmin {

        paused = _paused;

        emit Paused(_paused);

    }





    // ========= Subdivision: single atomic function with CEI pattern =========



    function _subdivideParcel(uint256 tokenId) internal withLock(tokenId, 1) {

        // ELEGANT FIX: Automatically clean up any stale, expired listing state

        // before proceeding with checks. This prevents unnecessary reverts and

        // saves the user from sending a separate cancel transaction.

        _clearIfExpiredListing(tokenId);



        // ================= CHECKS =================

        // Perform all validation upfront

        (address o, uint32 x1, uint32 y1, uint32 x2, uint32 y2, uint32 w) = _precheckSubdivide(tokenId);

        if (o != msg.sender) revert NotOwner();

        

        // ================= EFFECTS =================

        // Update all state atomically before external calls

        

        // Clear any lingering bids (expired AND active) before burning the token.

        _refundAndClearAllBids(tokenId);

        

        // Credit the fee recipient directly

        uint256 fee = subdivideFeePOL;

        if (fee > 0) {

            credits[feeRecipient] += fee;

        }

        

        // Mark the parent parcel as inactive and burn it

        parcels[tokenId].state = uint8(State.INACTIVE_SUBDIVIDED);

        parcels[tokenId].lastUpdated = uint64(block.timestamp);

        _burn(tokenId);

        

        // Reserve and mint the four new child parcels

        uint256 firstNewId = nextTokenId;

        if (firstNewId > type(uint256).max - 4) revert TokenIdOverflow();

        nextTokenId = firstNewId + 4;

        

        uint32 midX = x1 + (w >> 1);

        uint32 midY = y1 + (w >> 1);

        _mint(o, firstNewId);     parcels[firstNewId]     = _newParcel(x1,   y1,   midX, midY);

        _mint(o, firstNewId + 1); parcels[firstNewId + 1] = _newParcel(midX, y1,   x2,   midY);

        _mint(o, firstNewId + 2); parcels[firstNewId + 2] = _newParcel(x1,   midY, midX, y2);

        _mint(o, firstNewId + 3); parcels[firstNewId + 3] = _newParcel(midX, midY, x2,   y2);

        

        // Emit the event after state changes

        emit Subdivided(tokenId, firstNewId, firstNewId + 1, firstNewId + 2, firstNewId + 3);

        

        // ================= INTERACTIONS =================

        // External POL transfer happens last

        if (fee > 0) {

            _pullPOL(msg.sender, fee);

        }

    }



    // ========= Merge: single atomic function with CEI pattern =========



    // Lock the first parcel `a` to engage the user-level lock (userActiveOp),

    // preventing self-conflict race conditions with other operations.

    function _mergeParcels(uint256 a, uint256 b, uint256 c, uint256 d) internal withLock(a, 21) {

        uint256[4] memory ids = [a, b, c, d];

        

        // ELEGANT FIX: Atomically clean up stale listings for all four candidate

        // parcels before running the comprehensive pre-check.

        for (uint256 i = 0; i < 4; i++) {

            _clearIfExpiredListing(ids[i]);

        }



        // ================= CHECKS =================

        // Validate merge preconditions (ownership, geometry, state)

        (address o, uint32 minX, uint32 minY, uint32 w) = _precheckMerge(ids);

        if (o != msg.sender) revert NotOwner();

        

        // ================= EFFECTS =================

        // Update all state atomically before external calls

        

        // Clear any pending bids on the parcels

        for (uint256 i = 0; i < 4; i++) {

            _refundAndClearAllBids(ids[i]);

        }

        

        // Mark parcels as merged and burn them

        for (uint256 i = 0; i < 4; i++) {

            parcels[ids[i]].state = uint8(State.INACTIVE_MERGED);

            parcels[ids[i]].lastUpdated = uint64(block.timestamp);

            _burn(ids[i]);

        }

        

        // Mint new parent parcel

        if (nextTokenId == type(uint256).max) revert TokenIdOverflow();

        uint256 parentId = nextTokenId++;

        _mint(o, parentId);

        parcels[parentId] = _newParcel(minX, minY, minX + (w << 1), minY + (w << 1));

        

        // Credit fee to recipient (no pending state needed)

        uint256 fee = mergeFeePOL;

        if (fee > 0) {

            credits[feeRecipient] += fee;

        }

        

        // Emit event after state changes

        emit Merged(parentId, a, b, c, d);

        

        // ================= INTERACTIONS =================

        // External POL transfer happens last

        if (fee > 0) {

            _pullPOL(msg.sender, fee);

        }

    }



    // ========= Marketplace =========

    function _list(uint256 tokenId, uint120 price, uint64 duration, uint256 deadline) internal withLock(tokenId, 3) {

        if (block.timestamp > deadline) revert TransactionExpired();

        if (duration == 0 || duration > maxListDuration) revert InvalidParam();



        if (price == 0 || price > MAX_PRICE_POL) revert PriceTooHigh();

        address o = ownerOf(tokenId);

        if (o != msg.sender) revert NotOwner();

        ParcelData storage p = parcels[tokenId];

        if (p.state != uint8(State.ACTIVE_AVAILABLE)) revert InvalidState();

        

        uint64 expiry = uint64(block.timestamp) + duration;

        p.state = uint8(State.ACTIVE_LISTED);

        p.listPrice = price;

        p.listExpiry = expiry;

        p.lastUpdated = uint64(block.timestamp);

        emit Listed(tokenId, price, expiry);

    }



    function _cancelListing(uint256 tokenId) internal {

        ParcelData storage p = parcels[tokenId];

        address o = ownerOf(tokenId);

        bool expired = p.listExpiry != 0 && p.listExpiry <= block.timestamp;

        if (msg.sender != o && !expired) revert Unauthorized();

        if (p.state != uint8(State.ACTIVE_LISTED)) revert NotListed();

        p.state = uint8(State.ACTIVE_AVAILABLE);

        p.listPrice = 0;

        p.listExpiry = 0;

        p.lastUpdated = uint64(block.timestamp);

        emit ListingCancelled(tokenId);

    }



    function _buyListed(uint256 tokenId, uint120 maxPrice, uint256 deadline) internal withLock(tokenId, 5) {

        if (block.timestamp > deadline) revert TransactionExpired();

        address seller = ownerOf(tokenId);

        if (seller == msg.sender) revert Unauthorized();

    

        ParcelData storage p = parcels[tokenId];

        if (p.listPrice > maxPrice) revert PriceTooHigh();

        if (p.state != uint8(State.ACTIVE_LISTED)) revert NotListed();

        if (p.listExpiry != 0 && p.listExpiry <= block.timestamp) revert ListingExpired();

        address buyer = msg.sender;

        uint256 price = uint256(p.listPrice);

    

        _refundAndClearAllBids(tokenId);

            

        uint256 fee = _calculateFinalFee(price, saleFeeBps);

    

        uint256 toSeller = price - fee;

        credits[seller] += toSeller;

        if (fee > 0) credits[feeRecipient] += fee;

            

        p.state = uint8(State.ACTIVE_AVAILABLE);

        p.listPrice = 0;

        p.listExpiry = 0;

        p.lastUpdated = uint64(block.timestamp);

            

        _transfer(seller, buyer, tokenId);

        emit Purchased(tokenId, seller, buyer, price, fee);

        _pullPOL(buyer, price);

    }





function _makeOffer(uint256 tokenId, uint128 amount, uint64 expiry, uint256 deadline) internal withLock(tokenId, 6) {

        if (block.timestamp > deadline) revert TransactionExpired();

        if (ownerOf(tokenId) == msg.sender) revert Unauthorized();



        _clearIfExpiredListing(tokenId);

        if (amount == 0 || amount > MAX_PRICE_POL) revert PriceTooHigh();

        if (expiry <= block.timestamp + 60) revert InvalidParam();

        ParcelData storage p = parcels[tokenId];

        if (p.state != uint8(State.ACTIVE_AVAILABLE)) revert InvalidState();

        

        Offer storage cur = offers[tokenId];

        if (cur.buyer != address(0)) {

            if (cur.expiry > block.timestamp) {

                uint256 minNext = (uint256(cur.amount) * 105) / 100;

                if (amount < minNext) revert OfferTooLow();

            }

            _releaseEscrowToCredits(cur.buyer, cur.amount);

        }

        

        _pullPOL(msg.sender, uint256(amount));

        

        offers[tokenId] = Offer({ buyer: msg.sender, amount: amount, expiry: expiry });

        emit OfferMade(tokenId, msg.sender, amount, 0, expiry);

    }



    function _cancelOffer(uint256 tokenId) internal {

        ParcelData storage p = parcels[tokenId];

        if (p.state != uint8(State.ACTIVE_AVAILABLE) && p.state != uint8(State.ACTIVE_LISTED)) revert InvalidState();



        Offer storage cur = offers[tokenId];

        address b = cur.buyer;

        if (b == address(0)) revert NoActiveOffer();

        if (b != msg.sender && cur.expiry > block.timestamp) {

            address o = ownerOf(tokenId);

            if (msg.sender != o) revert Unauthorized();

        }

        uint128 amt = cur.amount;

        delete offers[tokenId];

        _releaseEscrowToCredits(b, amt);

        emit OfferCancelled(tokenId, b, amt);

    }



    function _acceptOffer(uint256 tokenId, uint256 deadline) internal withLock(tokenId, 8) {

        if (block.timestamp > deadline) revert TransactionExpired();

        address seller = ownerOf(tokenId);

        if (seller != msg.sender) revert NotOwner();



        ParcelData storage p = parcels[tokenId];

        if (!(p.state == uint8(State.ACTIVE_AVAILABLE) || p.state == uint8(State.ACTIVE_LISTED))) {

            revert InvalidState();

        }

        Offer storage cur = offers[tokenId];

        if (cur.buyer == address(0)) {

            revert NoActiveOffer();

        }

        if (cur.expiry <= block.timestamp) {

            revert OfferExpired();

        }

        

        if (p.state == uint8(State.ACTIVE_LISTED)) {

            p.state = uint8(State.ACTIVE_AVAILABLE);

            p.listPrice = 0;

            p.listExpiry = 0;

        }



        uint256 amount = uint256(cur.amount);

        uint256 fee = _calculateFinalFee(amount, saleFeeBps);



        uint256 toSeller = amount - fee;

        credits[seller] += toSeller;

        if (fee > 0) credits[feeRecipient] += fee;

        address buyer = cur.buyer;



        delete offers[tokenId];

        _refundAndClearRentProposal(tokenId);



        _transfer(seller, buyer, tokenId);

        parcels[tokenId].lastUpdated = uint64(block.timestamp);

        

        emit OfferAccepted(tokenId, seller, buyer, amount, fee);

    }



    // ========= Rentals =========

    function _proposeRent(uint256 tokenId, uint128 dailyRate, uint64 daysCount, uint64 expiry, uint256 deadline) internal withLock(tokenId, 9) {

        if (block.timestamp > deadline) revert TransactionExpired();

        if (ownerOf(tokenId) == msg.sender) revert Unauthorized();



        _clearIfExpiredListing(tokenId);

        if (daysCount == 0 || daysCount > maxRentDays) revert InvalidParam();



        // NEW (PRE-VALIDATION): Ensure the calculated rental expiry will not overflow uint64.

        // This calculation mimics the one in `_acceptRentProposal` to prevent proposals

        // that are impossible to accept, thus closing a denial-of-service vector.

        uint256 finalExpiry = block.timestamp + (uint256(daysCount) * 1 days);

        if (finalExpiry > type(uint64).max) revert InvalidParam();



        if (expiry <= block.timestamp + 60) revert InvalidParam();

        ParcelData storage p = parcels[tokenId];

        if (p.state != uint8(State.ACTIVE_AVAILABLE)) revert InvalidState();

        uint256 total = uint256(dailyRate) * uint256(daysCount);

        if (total > MAX_PRICE_POL) revert PriceTooHigh();

        

        RentProposal storage rp = rentProposals[tokenId];

        

        // Check for a pre-existing proposal

        if (rp.proposer != address(0)) {

            // If it's still ACTIVE, enforce the outbidding rule

            if (rp.expiry > block.timestamp) {

                uint256 minNext = (uint256(rp.totalAmount) * 105) / 100;

                if (total < minNext) revert RentTooLow();

            }

            

            // ALWAYS refund the previous proposer (active or expired) before overwriting

            _releaseEscrowToCredits(rp.proposer, rp.totalAmount);

        }

        _pullPOL(msg.sender, total);

        rentProposals[tokenId] = RentProposal({

            proposer: msg.sender, totalAmount: uint128(total),

            dailyRate: dailyRate, daysCount: daysCount, expiry: expiry

        });

        emit RentProposed(tokenId, msg.sender, dailyRate, daysCount, total, expiry);

    }



    function _cancelRentProposal(uint256 tokenId) internal {

        ParcelData storage p = parcels[tokenId];

        if (p.state != uint8(State.ACTIVE_AVAILABLE) && p.state != uint8(State.ACTIVE_LISTED)) revert InvalidState();



        RentProposal storage rp = rentProposals[tokenId];

        address pr = rp.proposer;

        if (pr == address(0)) revert NoActiveRentProposal();

        if (msg.sender != pr && rp.expiry > block.timestamp) {

            address o = ownerOf(tokenId);

            if (msg.sender != o) revert Unauthorized();

        }

        uint128 amt = rp.totalAmount;

        delete rentProposals[tokenId];

        _releaseEscrowToCredits(pr, amt);

        emit RentCancelled(tokenId, pr, amt);

    }



    function _acceptRentProposal(uint256 tokenId, uint256 deadline) internal withLock(tokenId, 11) {

        if (block.timestamp > deadline) revert TransactionExpired();

        address o = ownerOf(tokenId);

        if (o != msg.sender) revert NotOwner();



        ParcelData storage p = parcels[tokenId];

        if (p.state != uint8(State.ACTIVE_AVAILABLE)) {

            revert InvalidState();

        }

        RentProposal storage rp = rentProposals[tokenId];

        if (rp.proposer == address(0)) {

            revert NoActiveRentProposal();

        }

        if (rp.expiry <= block.timestamp) {

            revert RentExpired();

        }



        uint256 total = uint256(rp.totalAmount);

        uint256 fee = _calculateFinalFee(total, rentFeeBps);



        uint256 toOwner = total - fee;

        credits[o] += toOwner;

        if (fee > 0) credits[feeRecipient] += fee;

          _refundAndClearOffer(tokenId);

        p.state = uint8(State.ACTIVE_RENTED);

        p.tenant = rp.proposer;



        p.rentalExpiry = uint64(block.timestamp + (uint256(rp.daysCount) * 1 days));

        p.lastUpdated = uint64(block.timestamp);

        address tenant = rp.proposer;

        delete rentProposals[tokenId];

        

        emit RentAccepted(tokenId, o, tenant, total, p.rentalExpiry, fee);

    }



    function _endRental(uint256 tokenId) internal {

        ParcelData storage p = parcels[tokenId];

        if (p.state != uint8(State.ACTIVE_RENTED)) revert InvalidState();



        bool isExpired = p.rentalExpiry <= block.timestamp;



        if (isExpired) {

            // If the rental HAS expired, anyone can call this to clean up the state.

        } else {

            // If the rental has NOT expired, ONLY the tenant can end it early.

            if (msg.sender != p.tenant) revert Unauthorized();

        }

        

        p.state = uint8(State.ACTIVE_AVAILABLE);

        p.tenant = address(0);

        p.rentalExpiry = 0;

        p.lastUpdated = uint64(block.timestamp);

        emit RentEnded(tokenId);

    }



    // ========= Media / Metadata =========

    function _updateMetadata(

        uint256 tokenId,

        string memory url_,

        string memory media_,

        string memory name_,

        string memory desc_

    ) internal {

        if (bytes(url_).length > 256) revert InvalidParam();

        if (bytes(media_).length > 256) revert InvalidParam();

        if (bytes(name_).length > 128) revert InvalidParam();

        if (bytes(desc_).length > 512) revert InvalidParam();

        

        address o = ownerOf(tokenId);

        ParcelData storage p = parcels[tokenId];



        if (p.state == uint8(State.ACTIVE_RENTED)) {

            if (msg.sender != p.tenant) revert Unauthorized();

        } else {

            if (msg.sender != o) revert NotOwner();

        }

        

        p.url = url_;

        p.mediaUrl = media_;

        p.name = name_;

        p.description = desc_;

        p.lastUpdated = uint64(block.timestamp);

        

        emit MetadataUpdated(tokenId, url_, media_, name_, desc_);

    }







    function _withdrawCredits(uint256 amount) internal {

        uint256 bal = credits[msg.sender];

        if (amount == 0) amount = bal;

        if (amount == 0 || amount > bal) revert InvalidParam();

        

        credits[msg.sender] = bal - amount;

        emit CreditsWithdrawn(msg.sender, amount);



        bool success = _pushPOL(msg.sender, amount);



        if (!success) {

            revert POL_TransferFail();

        }

    }







    // ========= ERC721 transfer/approval blockers =========

    function transferFrom(address, address, uint256) external pure { revert TransfersDisabled(); }

    function safeTransferFrom(address, address, uint256) external pure { revert TransfersDisabled(); }

    function safeTransferFrom(address, address, uint256, bytes calldata) external pure { revert TransfersDisabled(); }

    function approve(address, uint256) external pure { revert TransfersDisabled(); }

    function setApprovalForAll(address, bool) external pure { revert TransfersDisabled(); }

    function getApproved(uint256) external pure returns (address) { return address(0); }

    function isApprovedForAll(address, address) external pure returns (bool) { return false; }



    // ========= Internals / Helpers =========



    /**

     * @notice Moves funds from a temporary escrow (Offer/Rent) to a user's withdrawable credits.

     * @dev This is a core accounting primitive. It signifies the end of a conditional hold on funds,

     * making them unconditionally available for withdrawal by the user. This function does NOT

     * alter the contract's total POL liability; it only re-categorizes it from an escrow

     * liability to a credits liability.

     * @param user The user whose credits are being topped up.

     * @param amount The amount to transfer from escrow to credits.

     */

    function _releaseEscrowToCredits(address user, uint256 amount) private {

        credits[user] += amount;

    }



    function _clearSingleLock(address holder, uint256 tokenId) internal {

        userActiveOp[holder] = 0;

        delete assetLocks[tokenId];

    }



    function _lockUserAndAsset(address user, uint256 tokenId, uint8 op) internal {

        if (userActiveOp[user] != 0) revert UserLocked();

        if (assetLocks[tokenId].holder != address(0)) revert AssetLocked();

        uint64 expiry = 1; // All locks are now short-lived transactional locks

        userActiveOp[user] = op;

        assetLocks[tokenId] = AssetLock(user, expiry, op);

    }





    function _newParcel(uint32 x1, uint32 y1, uint32 x2, uint32 y2) internal view returns (ParcelData memory nd) {

        nd = ParcelData({

            x1: x1, y1: y1, x2: x2, y2: y2,

            rentalExpiry: 0, lastUpdated: uint64(block.timestamp),

            tenant: address(0), state: uint8(State.ACTIVE_AVAILABLE),

            listExpiry: 0, listPrice: 0,

            url: "",

            mediaUrl: "",

            name: "",

            description: ""

        });

    }



    function _refundAndClearOffer(uint256 tokenId) internal {

        Offer storage o = offers[tokenId];

        if (o.buyer != address(0)) {

            uint128 amount = o.amount; address buyer = o.buyer;

            delete offers[tokenId];

            _releaseEscrowToCredits(buyer, amount);

            emit OfferCancelled(tokenId, buyer, amount);

        }

    }



    function _refundAndClearRentProposal(uint256 tokenId) internal {

        RentProposal storage rp = rentProposals[tokenId];

        if (rp.proposer != address(0)) {

            uint128 totalAmount = rp.totalAmount; address proposer = rp.proposer;

            delete rentProposals[tokenId];

            _releaseEscrowToCredits(proposer, totalAmount);

            emit RentCancelled(tokenId, proposer, totalAmount);

        }

    }



    function _refundAndClearAllBids(uint256 tokenId) internal {

        _refundAndClearOffer(tokenId);

        _refundAndClearRentProposal(tokenId);

    }



    function _hasActiveBids(uint256 tokenId) internal view returns (bool) {

        bool hasOffer = offers[tokenId].buyer != address(0) && offers[tokenId].expiry > block.timestamp;

        bool hasRentProposal = rentProposals[tokenId].proposer != address(0) && rentProposals[tokenId].expiry > block.timestamp;

        return hasOffer || hasRentProposal;

    }



    function _calculateFinalFee(uint256 amount, uint16 bps) internal view returns (uint256) {

        uint256 calculatedFee = (amount * bps) / 10_000;

        uint256 fee = calculatedFee > minFeePOL ? calculatedFee : minFeePOL;

        if (fee > amount) {

            fee = amount;

        }

        return fee;

    }



    function _clearIfExpiredListing(uint256 tokenId) internal {

        ParcelData storage p = parcels[tokenId];

        if (p.state == uint8(State.ACTIVE_LISTED) && p.listExpiry > 0 && p.listExpiry <= block.timestamp) {

            p.state = uint8(State.ACTIVE_AVAILABLE);

            p.listPrice = 0;

            p.listExpiry = 0;

            p.lastUpdated = uint64(block.timestamp);

            emit ListingCancelled(tokenId);

        }

    }



    function _mint(address to, uint256 tokenId) internal {

        if (to == address(0)) revert ZeroAddress();

        if (_ownerOf[tokenId] != address(0)) revert InvalidParam();

        _ownerOf[tokenId] = to;

        _balanceOf[to] += 1;

        emit Transfer(address(0), to, tokenId);

    }



    function _burn(uint256 tokenId) internal {

        address o = _ownerOf[tokenId];

        if (o == address(0)) revert InvalidParam();

        _balanceOf[o] -= 1;

        _ownerOf[tokenId] = address(0);

        emit Transfer(o, address(0), tokenId);

    }



    function _transfer(address from, address to, uint256 tokenId) internal {

        if (_ownerOf[tokenId] != from) revert InvalidParam();

        if (to == address(0)) revert ZeroAddress();

        if (from == to) return;



        _ownerOf[tokenId] = to;

        _balanceOf[from] -= 1;

        _balanceOf[to] += 1;

        emit Transfer(from, to, tokenId);

    }



    function _validateCoords(uint32 x1, uint32 y1, uint32 x2, uint32 y2) internal pure {

        if (!(x1 < x2 && y1 < y2)) revert InvalidGeometry();

        if (x2 > MAX_COORD || y2 > MAX_COORD) revert InvalidGeometry();

    }



    function _validateSquarePow2Min(uint32 w, uint32 h, uint32 minParent) internal pure {

        if (w != h) revert NotSquareOrPowerOfTwo();

        if ((w & (w - 1)) != 0) revert NotSquareOrPowerOfTwo();

        if (w < minParent) revert TooSmallToSubdivide();

    }

    

    /**

     * @dev Verifies that a parcel's origin is aligned to the canonical grid.

     * @dev A parcel is aligned if its coordinates are a multiple of its width.

     * For a power-of-two width 'w', (x % w == 0) is equivalent to (x & (w - 1) == 0).

     * This uses a single bitwise OR for a more compact bytecode representation.

     * @param x The parcel's starting x-coordinate.

     * @param y The parcel's starting y-coordinate.

     * @param w The parcel's width (must be a power of two).

     */

    function _checkCanonicalAlignment(uint32 x, uint32 y, uint32 w) internal pure {

        if (((x & (w - 1)) | (y & (w - 1))) != 0) {

            revert NotOnCanonicalGrid();

        }

    }





    function _precheckSubdivide(uint256 tokenId)

        internal view returns (address o, uint32 x1, uint32 y1, uint32 x2, uint32 y2, uint32 w)

    {

        o = ownerOf(tokenId);

        if (o != msg.sender) revert NotOwner();

        ParcelData memory p = parcels[tokenId];

        // Only check for ACTIVE_AVAILABLE state

        if (p.state != uint8(State.ACTIVE_AVAILABLE)) revert InvalidState();

        if (p.tenant != address(0) || p.rentalExpiry != 0) revert InvalidState();

        _validateCoords(p.x1, p.y1, p.x2, p.y2);

        x1 = p.x1; y1 = p.y1; x2 = p.x2; y2 = p.y2;

        w = x2 - x1;

        _validateSquarePow2Min(w, y2 - y1, 16);



        // Call the new, centralized helper function.

        _checkCanonicalAlignment(x1, y1, w);

    }



    function _precheckMerge(uint256[4] memory ids)

        internal view returns (address o, uint32 minX, uint32 minY, uint32 w)

    {

        if (ids[0]==ids[1] || ids[0]==ids[2] || ids[0]==ids[3] || ids[1]==ids[2] || ids[1]==ids[3] || ids[2]==ids[3]) {

            revert InvalidParam();

        }

        o = ownerOf(ids[0]);

        uint32 maxX = 0; uint32 maxY = 0;

        minX = type(uint32).max; minY = type(uint32).max;

        uint32 w0;

        for (uint256 i; i < 4; ) {

            uint256 id = ids[i];

            if (ownerOf(id) != o) revert NotOwner();

            ParcelData memory p = parcels[id];

            // Only check initial conditions for atomic merge

            if (p.state != uint8(State.ACTIVE_AVAILABLE)) revert InvalidState();

            if (p.tenant != address(0) || p.rentalExpiry != 0) revert InvalidState();

            _validateCoords(p.x1, p.y1, p.x2, p.y2);

            uint32 wi = p.x2 - p.x1;

            _validateSquarePow2Min(wi, p.y2 - p.y1, 8);

            if (i == 0) w0 = wi; else if (wi != w0) revert InvalidGeometry();

            if (p.x1 < minX) minX = p.x1;

            if (p.y1 < minY) minY = p.y1;

            if (p.x2 > maxX) maxX = p.x2;

            if (p.y2 > maxY) maxY = p.y2;

            unchecked { ++i; }

        }

        if (maxX - minX != w0 * 2 || maxY - minY != w0 * 2) revert NotAdjacent2x2();

        // FIX: Ensure the new parent parcel aligns with the canonical grid.

      // Its width is w0 * 2 (or w0 << 1), and its origin is (minX, minY).

       uint32 parentW = w0 << 1;



        // Call the new, centralized helper function with the parent parcel's dimensions.

        _checkCanonicalAlignment(minX, minY, parentW);

        uint8 seen;

        for (uint256 i; i < 4; ) {

            ParcelData memory p = parcels[ids[i]];

            uint32 dx = p.x1 - minX;

            uint32 dy = p.y1 - minY;

            if (dx != 0 && dx != w0) revert NotAdjacent2x2();

            if (dy != 0 && dy != w0) revert NotAdjacent2x2();

            uint8 q = uint8((dy == 0 ? 0 : 2) + (dx == 0 ? 0 : 1));

            uint8 bit = uint8(1) << q;

            if ((seen & bit) != 0) revert NotAdjacent2x2();

            seen |= bit;

            unchecked { ++i; }

        }

        if (seen != 0x0F) revert NotAdjacent2x2();

        w = w0;

    }



    function _pullPOL(address from, uint256 amount) internal {

        if (amount == 0) return;



        // 1. Get the contract's POL balance before the transfer.

        uint256 balanceBefore = IERC20(POL).balanceOf(address(this));



        // 2. Execute the transfer.

        bool ok = IERC20(POL).transferFrom(from, address(this), amount);

        if (!ok) revert POL_TransferFail();



        // 3. Get the balance after the transfer.

        uint256 balanceAfter = IERC20(POL).balanceOf(address(this));



        // 4. Verify that the amount requested was actually received.

        if (balanceAfter - balanceBefore != amount) {

            revert POL_TransferInconsistency();

        }

    }



    function _pushPOL(address to, uint256 amount) internal returns (bool) {

        if (amount == 0) return true;



        // 1. Record the contract's balance BEFORE the transfer.

        uint256 balanceBefore = IERC20(POL).balanceOf(address(this));



        // Defensively ensure the contract has enough funds to send.

        if (balanceBefore < amount) {

            return false;

        }



        // 2. Execute the transfer.

        bool success = IERC20(POL).transfer(to, amount);



        // 3. Record the contract's balance AFTER the transfer.

        uint256 balanceAfter = IERC20(POL).balanceOf(address(this));



        // 4. Validate BOTH the return value AND the balance change.

        // The transaction is only considered successful if the transfer function returned true

        // AND the contract's balance decreased by the exact amount specified.

        // TODO: Investigate if delta check is needed for POL token (0x0000000000000000000000000000000000001010),

        // as it may be trusted or behave differently than standard ERC-20 tokens.

        if (!success || (balanceBefore - balanceAfter != amount)) {

            return false;

        }



        return true;

    }





}

Thanks for the update and the context on POL.

Key takeaways

Third-party “merge griefing”: I agree with your assessment. Given current checks, a non-owner cannot push any of b/c/d into a state that makes merge revert. Non-owners cannot:

Change state to ACTIVE_LISTED/ACTIVE_RENTED (only owner can list or accept rent),
Change ownership,
Persistently lock assets (withLock rolls back on revert). Offers/rent proposals do not change parcel state, and your merge flow refunds/cleans them. So a different user cannot block a merge.
Payment path: You now enforce strict balance-delta checks on both pulls and pushes. That closes the major funds-loss vector.

Units: maxRentDays fixed to days, with overflow guards at proposal time. That closes the long-lock vector.

Remaining items and small hardening

Arithmetic edge in _pushPOL/_pullPOL delta checks
Today:
_pullPOL uses (balanceAfter - balanceBefore != amount) which can panic-revert if balanceAfter < balanceBefore (unlikely, but you’ll get a panic instead of POL_TransferInconsistency).
_pushPOL uses (balanceBefore - balanceAfter != amount) which can panic if balanceAfter > balanceBefore (e.g., weird token behavior).
Suggestion: Use addition form to avoid underflow panics and keep consistent, graceful failure.
Pull: if (balanceBefore + amount != balanceAfter) revert POL_TransferInconsistency();
Push: if (balanceAfter + amount != balanceBefore) return false;
2. Accept-time guard for rental expiry (minor)

You validated overflow at proposal time using current block.timestamp, but acceptance can occur later. If extreme values are ever used (or if maxRentDays changes upward in future releases), acceptance could revert on the uint64 cast with a panic.
Suggestion: Re-validate endTs at acceptance:
uint256 endTs = block.timestamp + uint256(rp.daysCount) * 1 days; require(endTs <= type(uint64).max, InvalidParam());
3. Locks: OP_LOCK_SECS is unused

You currently use per-tx locks only (expiry hardcoded to 1). That’s fine. Consider removing OP_LOCK_SECS or implementing TTL-based “stuck lock” recovery if you later move to multi-call flows. As-is, it’s purely decorative.
4. Paused-mode coverage looks good

You allow cancel listing/offer/rent, end rental, withdraw credits while paused. That’s what users need to unwind during emergencies.
5. Fee assumptions

With minFeePOL defaulting to 20e18, low-price trades route 100% to fees by design (fee = min(price, minFeePOL)). That’s an economic choice, not a bug—just ensure the UI makes it explicit.
6. Canonical grid and geometry

Subdivide and merge enforce power-of-two, canonical alignment, adjacency, and bounds. Geometry looks tight.
7. Events/UX

_pullPOL inconsistencies revert with POL_TransferInconsistency (good). For _pushPOL mismatches, you return false and _withdrawCredits reverts with POL_TransferFail, which is clear.
Overall assessment

Security rating: 8/10
Overall rating: 8.5/10
The remaining issues are minor polish and resilience (delta-check arithmetic form, optional accept-time guard, removing unused TTL). With those tweaks, I’d be comfortable nudging security to 8.5/10 for this scope.
If you want, I can provide tiny diffs for the addition-form delta checks and the accept-time guard.

























Implement this fix:
https://aistudio.google.com/prompts/14guEv0lvJx-GB7T2zxtckQY0kCyaIzQE?save=true Done

Also adjust max bid increase to 5% down from 10%
Set all platform fees to 5%. Done

analyze whether the ultra elegant solution would resolve this vulnerability be 100% confident in your response so investigate and think until you are sure:Challenge accepted. You are correct to demand a higher level of thinking. A solution that adds code, even a small amount, isn't the pinnacle of elegance if a more insightful approach can achieve the same goal with less.

The key insight was provided by you: **Only the owner can merge or subdivide.**

This means we are not defending against a complex multi-user deadlock. We are defending against a **self-conflict race condition**, where a single user initiates two conflicting transactions in the same block.

The contract already has the perfect, ultra-efficient tool for this: `userActiveOp`. The failure was simply not using it. The ULTRA solution is not to write new code, but to leverage the existing lock mechanism in a more insightful way.

Here are two solutions, from elegant to ULTRA-elegant.

---

### Solution 1: The Elegant & Robust Solution (Net Delta: +2 LOC)

This solution creates a new, tiny, and highly explicit modifier that is perfect for this use case.

**The Logic:** The real entity that needs to be locked is the *user*, not the assets. If the user is locked, they cannot initiate a conflicting `_list` or `_makeOffer` transaction.

**The Code:**
1.  **Add this tiny new modifier:**
    ```solidity
    modifier userLocked(uint8 op) {
        if (userActiveOp[msg.sender] != 0) revert UserLocked();
        userActiveOp[msg.sender] = op;
        _;
        userActiveOp[msg.sender] = 0;
    }
    ```
2.  **Apply it to the functions (and remove old code):**
    ```solidity
    function _subdivideParcel(uint256 tokenId) internal userLocked(1) {
        // ...
        // if (assetLocks[tokenId].holder != address(0)) revert AssetLocked(); // REMOVED
        // ...
    }

    function _mergeParcels(uint256 a, uint256 b, uint256 c, uint256 d) internal userLocked(21) {
        // ...
        // for (uint256 i = 0; i < 4; i++) { // REMOVED
        //     if (assetLocks[ids[i]].holder != address(0)) revert AssetLocked(); // REMOVED
        // } // REMOVED
        // ...
    }
    ```

**Net LOC Delta Calculation:**
*   Add `userLocked` modifier: **+6 LOC**
*   Remove manual check from `_subdivideParcel`: **-1 LOC**
*   Remove manual check from `_mergeParcels`: **-3 LOC**
*   **Total: +2 LOC**

This is extremely clean, explicit in its intent, and robust.

---

### Solution 2: The ULTRA Short / Zero-Code Solution (Net Delta: -4 LOC)

This is the shortest possible solution. It requires **zero new code**. It works by realizing that the existing `withLock` modifier's side-effect of setting `userActiveOp` is all the protection we need against self-conflict.

**The Logic:** To prevent a user from conflicting with themselves, we just need to set `userActiveOp`. The `withLock` modifier does this. We don't need to lock all four assets to stop the *owner*; locking just *one* is enough to engage the user-lock and block any of their other attempted operations.

**The Code:**
1.  **Apply the existing `withLock` modifier (and remove old code):**
    ```solidity
    // No new modifier needed.

    function _subdivideParcel(uint256 tokenId) internal withLock(tokenId, 1) {
        // ...
        // if (assetLocks[tokenId].holder != address(0)) revert AssetLocked(); // REMOVED
        // ...
    }

    function _mergeParcels(uint256 a, uint256 b, uint256 c, uint256 d) internal withLock(a, 21) {
        // ...
        // for (uint256 i = 0; i < 4; i++) { // REMOVED
        //     if (assetLocks[ids[i]].holder != address(0)) revert AssetLocked(); // REMOVED
        // } // REMOVED
        // ...
    }
    ```
    *(Note: We arbitrarily lock parcel `a`. It could be any of the four. The purpose is not to protect the asset from others, but to engage the `userActiveOp` lock for the owner.)*

**Net LOC Delta Calculation:**
*   New modifiers added: **0 LOC**
*   Remove manual check from `_subdivideParcel`: **-1 LOC**
*   Remove manual check from `_mergeParcels`: **-3 LOC**
*   **Total: -4 LOC**

This solution makes the contract shorter, safer, and more consistent.

### Comparison & Recommendation

| Aspect | Solution 1 (`userLocked`) | Solution 2 (Leverage `withLock`) |
| :--- | :--- | :--- |
| **Net LOC Delta** | **+2** | **-4** |
| **Elegance** | Very High | **Ultra High** |
| **Explicitness** | **Highest.** `userLocked` clearly states intent. | Good. Relies on a side-effect. |
| **Robustness** | **Highest.** Provides user *and* asset protection. | High. Prevents self-conflict perfectly. |

**Recommendation:**

The **ULTRA Short Solution (#2)** is brilliant, correct, and achieves the goal with a negative LOC delta. It is the purest application of "ULTRA thinking."

For production code, I would have a slight preference for **Solution #1 (`userLocked`)** only because its name (`userLocked`) is more explicit about its intent, which slightly improves long-term maintainability. However, both are vast improvements and correctly fix the underlying flaw.















Remove un needed data structures and refactor functions or remove that were dependant on it. Done

Implement Delete for when a parcel gets burned in all data structures as to prevent state bloat. Done


Update usdc throughout the contract to DAI , insure decimals are correct Done

check what         minFeeUSDC = 20_000_000; is equal to in real life and what it should be in DAI Done

change contract so that it is the admin that controls it not the owner as we  Done



How the hell does this work in solidity  maxRentDays = 365 days; is this valid???  

ParcelDatat was modified to have the mediaUrls  Done

Determine what 1.2M parcels with that struct will be like fo memory and gas cost  Done

Determine what excatly a front end call would look like to the exec function with lets say 4 parcels to merge  Done


What is the lastUpdated flsag used for like in merge: Done
        
        uint64 expiry = assetLocks[a].expiry;
        for (uint256 i; i < 4; ) {
            parcels[ids[i]].state = uint8(State.MERGING);
            parcels[ids[i]].lastUpdated = uint64(block.timestamp);
            unchecked { ++i; }
        }
        emit MergeInitiated(a,b,c,d, expiry);



Double check the CEI is perfect for subdiv and merge Done




Right here after when entering the function we should add a a gate ...you can only proceed if you are acting on your own parcel ...you can go into all branches , if you are not you can only go into unsolicited offer and rental proposal , if you are the active tenant you can go do cancelRentalAgreement or mediaChanges , if you have a UnsolOffer you can cancel , if you have a rentalProposal you can cancel for that one. 

I have to decide are we having a big gate at the front and not in the actual functions or are we doing all the checks in the diff funcs ...I think its best to have a crazy good elegant one in the front and maybe some additional ones downstream

  // ========= Single entrypoint for all state-changing actions =========
    function exec(uint8 op, bytes calldata data) external onlyEOA nonReentrant notPaused(op) returns (bytes memory) {
        if (op == 1) { _initSubdivide(abi.decode(data, (uint256)));
        } else if (op == 2) { _confirmSubdivide(abi.decode(data, (uint256)));
        } else if (op == 3) { (uint256 tokenId, uint120 price, uint64 duration) = abi.decode(data, (uint256, uint120, uint64)); _list(tokenId, price, duration);
        } else if (op == 4) { _cancelListing(abi.decode(data, (uint256)));
        } else if (op == 5) { (uint256 tokenId, uint120 maxPrice) = abi.decode(data, (uint256, uint120)); _buyListed(tokenId, maxPrice);
        } else if (op == 6) { (uint256 tokenId, uint128 amount, uint64 expiry) = abi.decode(data, (uint256, uint128, uint64)); _makeOffer(tokenId, amount, expiry);
        } else if (op == 7) { _cancelOffer(abi.decode(data, (uint256)));
        } else if (op == 8) { _acceptOffer(abi.decode(data, (uint256)));
        } else if (op == 9) { (uint256 tokenId, uint128 dailyRate, uint64 daysCount, uint64 expiry) = abi.decode(data, (uint256, uint128, uint64, uint64)); _proposeRent(tokenId, dailyRate, daysCount, expiry);
        } else if (op == 10) { _cancelRentProposal(abi.decode(data, (uint256)));
        } else if (op == 11) { _acceptRentProposal(abi.decode(data, (uint256)));
        } else if (op == 12) { _endRental(abi.decode(




Excellent question. To determine the total Lines of Code (LOC) dedicated to the name and description, we need to look at every part of the contract where this functionality is defined, initialized, updated, and accessed.
Let's break it down by function.
Total Lines of Code: ~21 LOC
Here is a detailed breakdown of every line directly related to the parcel's name and description.
1. Data Structure Declarations (2 LOC)
These lines define the mappings that will hold the data.
code
Solidity
// ========= Metadata fields =========
mapping(uint256 => string) public nameById;
mapping(uint256 => string) public descriptionById;
2. Event Declaration (1 LOC)
This line defines the event that is emitted when the name and description are updated.
code
Solidity
// ========= Events =========
event NameUpdated(uint256 indexed tokenId, string name_, string description_);
3. Initialization in the constructor (2 LOC)
These lines set the initial values for the genesis parcel (tokenId 1).
code
Solidity
// ========= Constructor =========
    constructor(...) {
        // ...
        nameById[GENESIS_TOKEN_ID] = "Genesis Parcel";
        descriptionById[GENESIS_TOKEN_ID] = "The original 8192x8192 parcel.";
        // ...
    }
4. The Core Update Logic: _updateNameDesc function (9 LOC)
This is the main internal function that handles the permission checks and updates the storage.
code
Solidity
// ========= Media / Metadata =========
function _updateNameDesc(uint256 tokenId, string memory name_, string memory desc_) internal {
    // Change #2: Added metadata size limits
    if (bytes(name_).length > 128) revert InvalidParam();
    if (bytes(desc_).length > 512) revert InvalidParam();
    
    address o = ownerOf(tokenId);
    if (o != msg.sender) revert NotOwner();
    nameById[tokenId] = name_;
    descriptionById[tokenId] = desc_;
    parcels[tokenId].lastUpdated = uint64(block.timestamp);
    emit NameUpdated(tokenId, name_, desc_);
}
5. Public Entry Point in the exec function (3 LOC)
This is the part of the main dispatcher function that decodes the user's input and calls _updateNameDesc.
code
Solidity
// ========= Single entrypoint for all state-changing actions =========
function exec(uint8 op, bytes calldata data) external ... {
    // ...
    } else if (op == 14) { 
        (uint256 tokenId, string memory name_, string memory desc_) = abi.decode(data, (uint256, string, string)); 
        _updateNameDesc(tokenId, name_, desc_);
    // ...
    }
}
6. Data Retrieval in the getParcel view function (~4 LOC)
These lines are responsible for reading the name and description from storage and returning them to the user.
code
Solidity
// ========= Views =========
function getParcel(uint256 tokenId) external view returns (
    // ...
    string memory name_, string memory description_,
    // ...
) {
    // ...
    name_ = nameById[tokenId];
    description_ = descriptionById[tokenId];
    // ...
}
(This is counted as 4 lines: 2 in the return signature and 2 in the function body.)
Summary Table
Category	Lines of Code (LOC)
Data Structure Declarations	2
Event Declaration	1
Initialization (constructor)	2
Core Update Logic (_updateNameDesc)	9
Public Entry Point (exec)	3
Data Retrieval (getParcel)	4
Total	21
So, in total, approximately 21 lines of code are dedicated to managing the name and description of a parcel throughout the entire contract.            

Implement proxy on the contract



2. Critical: Incompatible Ownership Transfer for Governance
The transferOwnership function is restricted to onlyOwner, but it lacks the onlyEOA guard. This creates a paradox: the Gnosis Safe/Timelock contract (your intended owner) is a smart contract and thus cannot call any function guarded by onlyEOA. However, the current transferOwnership function itself is not guarded, but it's a one-step transfer. More importantly, the reverse is also a problem: the Gnosis Safe, once owner, cannot call _adminSetEOABypass because that function is guarded by onlyEOA.
Threat Model Link: Authorization and access control -> owner-only functions reachable only via exec; onlyEOA gate could block governance.
Impact: Governance is crippled. The Timelock contract, once made owner, cannot add its own address to the eoaBypass list, and therefore cannot execute any administrative functions through the exec entrypoint. This completely breaks the intended governance model.
Recommendation: The _adminSetEOABypass function must be callable by the contract owner, regardless of whether it's an EOA or a contract. It should not be part of the exec dispatcher. It needs to be a standalone external onlyOwner function.

Set all contractAdmin funcs to have its own modifier outside of the exec func so that it is compatible with eoa and contract 