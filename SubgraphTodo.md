Subgraph Update Plan for IPBMax Event Compatibility

Overview
- This contract now emits events aligned to the subgraph’s data model with minimal logic changes.
- Several legacy events were renamed or replaced to match expected shapes; some gained additional fields (IDs, owner, arrays).
- Update the subgraph manifest (subgraph.yaml) and mappings to consume the new events and parameters.

Manifest Updates (source events)
- Replace/rename event handlers as follows:
  - Listed → ParcelListed
  - ListingCancelled (signature changed; keep same name) → ListingCancelled
  - Purchased → ParcelSold
  - Subdivided → ParcelSubdivided
  - Merged → ParcelsMerged
  - Add: InitialParcelCreated → InitialParcelCreated
  - Add: ParcelCreated → ParcelCreated
  - RentProposed → RentalProposalMade
  - RentAccepted → RentalAccepted (note: name changed from RentAccepted)
  - RentCancelled → RentalProposalCancelled
  - RentEnded → RentalEnded
  - Add/confirm handler for ParcelContentUpdated (content = imageURL)
  - Optional: Add handler for ParcelTextUpdated (name/description) if the subgraph wants to store text fields from-chain
  - Replace DiamondInitialized → contractInitialized

New/Changed Event Signatures

1) contractInitialized
- Solidity: event contractInitialized(uint256 timestamp, address indexed owner)
- Action: Initialize Status/Settings entity when seen.

2) ParcelListed
- Solidity: event ParcelListed(uint256 indexed parcelId, address indexed seller, uint256 price, bool isPublic, uint256 expiresAt)
- Replace handler for Listed(tokenId, price, expiry)
- Mapping changes:
  - parcelId: same as tokenId
  - seller: set Listing.seller
  - price, expiresAt: same semantics
  - isPublic: always true from contract; keep field or ignore

3) ListingCancelled
- Solidity: event ListingCancelled(uint256 indexed parcelId, address indexed seller)
- Replace handler that previously accepted only parcelId
- Mapping changes: seller available as an indexed param; use to set Listing.status = Canceled and record who canceled if tracked.

4) ParcelSold
- Solidity: event ParcelSold(uint256 indexed parcelId, address indexed seller, address indexed buyer, uint256 price)
- Replace Purchased
- Mapping changes: fee no longer in event; if fee needed, derive externally or ignore; update Parcel.owner to buyer; close Listing as Sold.

5) ParcelSubdivided
- Solidity: event ParcelSubdivided(uint256 indexed parentTokenId, address indexed owner, uint256[4] childTokenIds)
- Replace Subdivided
- Mapping changes: mark parent Parcel as burned/inactive; create child Parcels with IDs from array; set owner to owner param.

6) ParcelsMerged
- Solidity: event ParcelsMerged(uint256[4] mergedParcelIds, address indexed owner, uint256 indexed newParcelId)
- Replace Merged
- Mapping changes: mark the four child Parcel entities as burned/inactive; create new Parcel with newParcelId; set owner.

7) InitialParcelCreated
- Solidity: event InitialParcelCreated(uint256 indexed tokenId, address indexed owner, uint64 x1, uint64 y1, uint64 x2, uint64 y2, uint64 area)
- New handler.
- Mapping changes:
  - Initialize the very first Parcel entity on deployment using the coordinates and computed area.
  - Owner is the constructor’s `playerOne`.

8) ParcelCreated
- Solidity: event ParcelCreated(uint256 indexed parcelId, address indexed owner, uint256 x1, uint256 y1, uint256 x2, uint256 y2)
- New handler.
- Mapping changes:
  - Create a new Parcel entity with geometry and owner for each mint (genesis, subdivided children, merged parent).
  - This event occurs before/around ParcelSubdivided/ParcelsMerged. Ensure handlers don’t double-create but rather upsert by ID.

9) OfferMade
- Solidity: event OfferMade(uint256 indexed offerId, uint256 indexed parcelId, address indexed from, address to, uint256 offerAmount, uint256 expiryBlock, uint256 creationFee, uint256 offerFee, address feeRecipient, uint256 previousOfferId)
- Replace older signature; add ID and counterparty fields.
- Mapping changes:
  - Use `offerId` as entity ID for Offer.
  - `parcelId` is the tokenId.
  - `from` is offer maker; `to` is current owner.
  - `expiryBlock` is a Unix timestamp here (not a block number) — adjust field name or cast as needed.
  - `creationFee` and `offerFee` are 0 in this contract; keep fields for future use.
  - `feeRecipient` is the configured treasury; store if needed.
  - `previousOfferId` can link to the prior offer if present.

10) OfferAccepted
- Solidity: event OfferAccepted(uint256 indexed offerId, uint256 indexed parcelId, address indexed seller, address buyer, uint256 price)
- Replace older signature.
- Mapping: mark Offer as Accepted; update Parcel.owner to buyer; close any conflicting states.

11) OfferCancelled
- Solidity: event OfferCancelled(uint256 indexed offerId, uint256 indexed parcelId, address indexed from)
- Replace older signature.
- Mapping: set Offer status to Canceled; `from` is the offer maker (also used when system cancels during other flows).

12) RentalProposalMade
- Solidity: event RentalProposalMade(uint256 indexed proposalId, uint256 indexed parcelId, address indexed proposer, address owner, uint256 rentalAmount, uint256 duration, uint256 proposalExpiry, uint256 outbidAmount, address outbidder, uint256 previousProposalId)
- Replace RentProposed.
- Mapping changes:
  - Use `proposalId` as RentalProposal entity ID.
  - `duration` is days; compute expiry timestamp = event.params.proposalExpiry for ease.
  - If `previousProposalId` != 0, update that proposal’s status to Outbid, and use `outbidAmount/outbidder` for context.

13) RentalAccepted
- Solidity: event RentalAccepted(uint256 indexed proposalId, uint256 indexed parcelId, address indexed owner, address tenant, uint256 rentalAmount, uint256 rentalExpiry)
- Replace RentAccepted.
- Mapping: mark RentalProposal as Accepted; create/activate Rental entity with tenant and rentalExpiry; link to Parcel.

14) RentalProposalCancelled
- Solidity: event RentalProposalCancelled(uint256 indexed proposalId, uint256 indexed parcelId, address indexed cancelledBy, uint256 refundAmount)
- Replace RentCancelled.
- Mapping: mark RentalProposal as Canceled; set `cancelledBy`.

15) RentalEnded
- Solidity: event RentalEnded(uint256 indexed parcelId, address indexed owner, address indexed tenant, address endedBy)
- Replace RentEnded.
- Mapping: mark active Rental entity as ended; use `endedBy` to distinguish expiry cleanup vs tenant early end.

16) ParcelContentUpdated
- Solidity: event ParcelContentUpdated(uint256 indexed parcelId, address indexed owner, string content, bytes32 contentHash)
- Mapping: `content` is the `imageURL`; `contentHash` is the integrity hash. Update Parcel.imageURL and hash accordingly.

17) ParcelTextUpdated (optional)
- Solidity: event ParcelTextUpdated(uint256 indexed parcelId, address indexed owner, string name, string description)
- Mapping: If desired, update Parcel.name/description using this event. Otherwise ignore and derive from off-chain metadata.
- Solidity: event ParcelContentUpdated(uint256 indexed parcelId, address indexed owner, string imageURL, string siteURL, string name, string description, bytes32 contentHash)
- New handler (previously content was inferred from MediaUpdateApproved/ParcelMediaUpdated).
- Mapping: Update Parcel’s content fields and integrity hash; this event fires on admin approval only. Keep existing MediaUpdateRequested/Approved/Rejected handlers if used.

Notes and Conventions
- No ParcelRented is emitted; treat RentalAccepted as the source of “rental started”. If the subgraph currently uses ParcelRented, switch to RentalAccepted to avoid duplicate Rental entities.
- expiryBlock fields in offers are timestamps; rename the entity field or document semantics to avoid confusion.
- isPublic is always true for ParcelListed; keep for future if listing scope changes.
- Legacy events (Listed, Purchased, Subdivided, Merged, RentProposed, RentAccepted, RentCancelled, RentEnded) should be removed from the manifest to prevent duplicate handling.

Testing Checklist
- Re-generate ABIs and update data source in subgraph to the new ABI.
- Re-run indexing from a clean state to validate entity transitions:
  1) List → Buy → Offer flow (OfferMade/Cancelled/Accepted)
  2) Rent proposal → Accept → End rental (RentalProposalMade/Accepted/Ended)
  3) Subdivide and Merge flows (ParcelSubdivided/ParcelsMerged)
  4) Media update request → approval → ParcelContentUpdated
  5) Constructor emission: contractInitialized
