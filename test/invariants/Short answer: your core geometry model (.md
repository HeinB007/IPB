Short answer: your core geometry model (axis-aligned, half‑open squares with power‑of‑two sides) and your subdivision/merge checks are mathematically sound and sufficient to preserve a perfect tiling if and only if minting is restricted to subdivision and merging. The code mostly enforces that. There are a couple of important correctness gaps and one big design question about “neighbor balance” (what you called “tons of small parcels beside it”), which your current rules do not enforce.

Deep review and findings:

A. Critical correctness issues

Stuck escrow on subdivision when expired offers/rent proposals exist on the parent
What happens:

_precheckSubdivide() requires no active offers/rents (i.e., not expired), but it says nothing about expired entries in offers[tokenId] or rentProposals[tokenId].
_subdivideParcel() burns the parent but never calls _refundAndClearAllBids(tokenId).
After burning, parent parcel state is INACTIVE_SUBDIVIDED. Your cancel functions require ACTIVE_AVAILABLE or ACTIVE_LISTED to cancel; so the buyer/proposer cannot cancel their (expired) escrow anymore.
Result: the escrow for the expired offer/rent proposal is permanently stuck in the contract; there is no path to credits for the user.
Fix:

Before burning the parent in _subdivideParcel, call _refundAndClearAllBids(tokenId).
This mirrors what you already do in _mergeParcels and when selling a listed parcel.
Suggested patch:
function _subdivideParcel(uint256 tokenId) internal {
// CHECKS
(address o, uint32 x1, uint32 y1, uint32 x2, uint32 y2, uint32 w) = _precheckSubdivide(tokenId);
if (o != msg.sender) revert NotOwner();
if (assetLocks[tokenId].holder != address(0)) revert AssetLocked();

// EFFECTS
// Clear any lingering bids (expired or not) before burning
_refundAndClearAllBids(tokenId);

uint256 fee = subdivideFeeDAI;
if (fee > 0) {
    credits[feeRecipient] += fee;
}
parcels[tokenId].state = uint8(State.INACTIVE_SUBDIVIDED);
parcels[tokenId].lastUpdated = uint64(block.timestamp);
_burn(tokenId);
...
// INTERACTIONS
if (fee > 0) _pullDAI(msg.sender, fee);
}

2. Expired listings block subdivide/merge until manually cleared

Today _precheckSubdivide and _precheckMerge require parcels be ACTIVE_AVAILABLE. If a parcel is ACTIVE_LISTED with an expired listExpiry, precheck fails and there’s no automatic clearing path.

You already solve this in other flows by calling _clearIfExpiredListing(tokenId).

Fix options:

Option A (recommended): At the top of _subdivideParcel and at the start of _mergeParcels (for all four ids), call _clearIfExpiredListing(tokenId) so expired listings don’t brick geometry actions.
Option B: Document that owners must call exec(op=4) to cancel or let a third party clear via _cancelListing if expired.
B. Big design gap: “Tons of small parcels beside it should not be able to merge”

What your code enforces:

Merge is local: only checks the 4 input tokens form a perfect 2x2 block, equal size, same owner; it is agnostic to neighbors outside the bounding box.
This allows “T‑junctions” and unbalanced adjacency: e.g., a newly created 16x16 can have neighbors consisting of multiple 8x8s along its edges. This still perfectly tiles the plane (no overlaps/gaps), but violates a stricter “balanced quadtree” aesthetic.
If you want to forbid merges when there are many small neighbors along any newly formed parent edge (i.e., enforce 2:1 quadtree balance), you must check neighbors of the merge bounding box. Your current data model has no spatial index to find neighboring parcels on-chain, so you cannot implement this rule efficiently as-is.

Possible approaches:

Enforce “sibling-only merges”:

Store parent-child lineage at subdivision time (e.g., a mapping parentId => [c1,c2,c3,c4], and childId => parentId and level).
Allow merges only of the exact four siblings that were created in the same subdivision step of a parent that previously existed.
This does not fully enforce 2:1 balance with neighbors, but it prevents arbitrary “cross-lineage” merges which can create some visually jarring configurations. It also makes the quadtree strictly reversible.
Enforce true 2:1 balance:

Maintain a quadtree spatial index keyed by (level, cellX, cellY) or a Morton/Z-order key. For each active parcel, register it in this index.
On merge, compute the would-be parent’s (level, cellX, cellY), then inspect neighbor cells at that parent level and the next finer level. Require that any touching neighbor has size ≥ childSize (typically this means neighbors are either parentSize or childSize; nothing smaller).
This is feasible on-chain only if you maintain the index during every state transition; otherwise lookups are O(N). Designing this index carefully is key to gas efficiency.
Accept T-junctions:

Document that the system only enforces a perfect tiling and power-of-two cells; neighbors may be at any granularity. This is the current behavior.
C. Smaller issues and suggestions

Merge min-size check uses TooSmallToSubdivide error

In _precheckMerge you call _validateSquarePow2Min(wi, hi, 8). This will revert TooSmallToSubdivide() if wi < 8, which can be confusing in a merge context. Consider splitting this into two helpers for clarity:
_validateSquarePow2(w, h) for shape
and a specific min-size check for merges with a dedicated error (e.g., TooSmallToMerge)
Aligning to power-of-two grid

Your alignment is emergent from construction (genesis at (0,0)-(8192,8192), splits at midpoints). You don’t explicitly assert x1 % w == 0 in code, but given minting only via subdivision/merge, misalignment can’t occur. If you want belt-and-suspenders, you can assert it in debug builds.
Paused mode and expired listing cleanups

_clearIfExpiredListing emits ListingCancelled and flips state but is callable only from some flows; consider also allowing a dedicated cleanup op that is “safe during pause,” like you did for _cancelListing and _withdrawCredits, so owners aren’t blocked from geometry actions by stale listings during pauses.
Reentrancy and external calls

You correctly do CEI and call _pullDAI last. exec is nonReentrant; all mutating functions go through exec, so you’re fine.
Perfect tiling invariant

Not explicitly checked globally (that would be expensive on-chain), but your mint/burn rules preserve it if and only if all creations come from subdivision/merge and there are no other ways to mint. You satisfy that.
Misc. friction

Because _precheckMerge and _precheckSubdivide require ACTIVE_AVAILABLE, owners cannot proceed if the token is ACTIVE_LISTED but expired; see fix above.
Asset locks: geometry ops don’t acquire locks but check locks. That’s fine; nonReentrant + ownership checks make concurrent geometry ops safe.
D. Test vectors to add

Subdivision when parent has expired offer or expired rent proposal:

Expect that the offer/proposal escrow is returned to credits, not stuck.
Merge when some of the four have expired listings:

If you adopt auto-clear, ensure that clear happens and merge proceeds.
Merging four 8x8 into 16x16 while neighbors along one side are two 8x8s (T-junction):

Decide whether this should succeed (current behavior) or fail (if you adopt neighbor balance). Add tests accordingly.
Attempted merge with one child slightly misaligned:

Should fail via NotAdjacent2x2.
Attempted subdivision of 8x8:

Should fail via TooSmallToSubdivide.
Attempted merge of <8x8 (should be impossible to produce), but test revert path anyway.

E. Conclusions

From a geometric/mathematical standpoint your checks for single-parcel validity, subdivision, and 2x2 merges are correct and maintain a perfect tiling.
Implementation is close, but there is a serious escrow-liveness bug on subdivision (stuck expired offers/rent proposals) and some UX friction with expired listings blocking geometry actions.
If your product requirement is “no merges when surrounded by many small neighbors,” that is not enforced by your current rules. You’ll need either lineage-based merges (sibling-only) or a quadtree index and neighbor-balance checks. Without that, your system allows T‑junctions (still a perfect tiling, just unbalanced).
If you want, I can sketch a minimal on-chain quadtree index design (keys, updates, neighbor queries) tailored to your 8192 grid and power-of-two cells so you can enforce 2:1 balance efficiently.