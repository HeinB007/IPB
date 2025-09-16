Of course. Here is the list of tests converted into a comprehensive checklist.

### 1. Contract Deployment & Initialization
*   [ ] Should deploy successfully with the correct initial admin and fee recipient.
*   [ ] Should correctly mint the genesis parcel (ID 1) to `playerOne`.
*   [ ] Should initialize the genesis parcel with the correct 8192x8192 coordinates.
*   [ ] Should set the genesis parcel state to `ACTIVE_AVAILABLE`.
*   [ ] Should set `nextTokenId` to 2.
*   [ ] Should revert if `playerOne` in the constructor is the zero address.
*   [ ] Should revert if `_feeRecipient` in the constructor is the zero address.

### 2. Admin & Pausability
*   [ ] Admin should be able to successfully transfer adminship to a new address.
*   [ ] Should emit an `AdminTransferred` event upon successful admin transfer.
*   [ ] Should revert if a non-admin attempts to transfer adminship (`Unauthorized`).
*   [ ] Should revert if attempting to transfer adminship to the zero address (`ZeroAddress`).
*   [ ] Admin should be able to pause the contract.
*   [ ] Admin should be able to unpause the contract.
*   [ ] Should emit a `Paused` event when the pause state is changed.
*   [ ] Should revert if a non-admin attempts to set the pause state (`Unauthorized`).
*   [ ] Should revert on a standard operation like `_list` when the contract is paused (`ContractPaused`).
*   [ ] Should allow `_cancelListing` to be called even when the contract is paused.
*   [ ] Should allow `_cancelOffer` to be called even when the contract is paused.
*   [ ] Should allow `_cancelRentProposal` to be called even when the contract is paused.
*   [ ] Should allow `_endRental` to be called even when the contract is paused.
*   [ ] Should allow `_withdrawCredits` to be called even when the contract is paused.

### 3. Concurrency Locks
*   [ ] Should revert if a user tries to start a new operation while their previous one is still locked (`UserLocked`).
*   [ ] Should revert if a user tries to operate on a parcel that is currently locked by another user (`AssetLocked`).
*   [ ] Should successfully acquire a user and asset lock at the beginning of a `withLock` modified function.
*   [ ] Should successfully release the user and asset lock upon completion of a `withLock` modified function.
*   [ ] Should release the lock even if the internal function call reverts.

### 4. Parcel Subdivision
*   [ ] Owner should be able to subdivide an `ACTIVE_AVAILABLE` parcel.
*   [ ] Should burn the parent parcel and set its state to `INACTIVE_SUBDIVIDED`.
*   [ ] Should mint four new child parcels to the owner with correct coordinates.
*   [ ] Should correctly increment `nextTokenId` by 4 after subdivision.
*   [ ] Should emit a `Subdivided` event with the correct parent and child token IDs.
*   [ ] Should charge the `subdivideFeePOL` and add it to the fee recipient's credits.
*   [ ] Should automatically clear an expired listing on a parcel before successfully subdividing it.
*   [ ] Should refund any active offers on a parcel before subdividing it.
*   [ ] Should refund any active rent proposals on a parcel before subdividing it.
*   [ ] Should revert if a non-owner attempts to subdivide a parcel (`NotOwner`).
*   [ ] Should revert when trying to subdivide a parcel that is not `ACTIVE_AVAILABLE` (`InvalidState`).
*   [ ] Should revert if trying to subdivide a parcel that is too small (width < 16) (`TooSmallToSubdivide`).
*   [ ] Should revert if trying to subdivide a non-square parcel (`NotSquareOrPowerOfTwo`).
*   [ ] Should revert if trying to subdivide a parcel whose width is not a power of two (`NotSquareOrPowerOfTwo`).
*   [ ] Should revert if trying to subdivide a parcel not aligned with the canonical grid (`NotOnCanonicalGrid`).
*   [ ] Should revert if the POL `transferFrom` fails during fee payment (`POL_TransferFail`).
*   [ ] Should revert if `nextTokenId` would overflow upon creating child parcels (`TokenIdOverflow`).

### 5. Parcel Merging
*   [ ] Owner should be able to merge four adjacent, same-sized, `ACTIVE_AVAILABLE` parcels.
*   [ ] Should burn the four child parcels and set their states to `INACTIVE_MERGED`.
*   [ ] Should mint one new parent parcel to the owner with the correct combined coordinates.
*   [ ] Should correctly increment `nextTokenId` by 1 after a merge.
*   [ ] Should emit a `Merged` event with the correct new parent and old child IDs.
*   [ ] Should charge the `mergeFeePOL` and credit it to the fee recipient.
*   [ ] Should automatically clear expired listings on all four parcels before successfully merging.
*   [ ] Should revert if the caller does not own all four parcels (`NotOwner`).
*   [ ] Should revert if any of the four parcels are not `ACTIVE_AVAILABLE` (`InvalidState`).
*   [ ] Should revert if the four parcels do not form a perfect 2x2 square (`NotAdjacent2x2`).
*   [ ] Should revert if the four parcels are not all the same size (`InvalidGeometry`).
*   [ ] Should revert if duplicate token IDs are provided as input (`InvalidParam`).
*   [ ] Should revert if the resulting merged parcel would not be on the canonical grid (`NotOnCanonicalGrid`).
*   [ ] Should revert if the POL `transferFrom` for the fee fails (`POL_TransferFail`).

### 6. Listing Parcels for Sale
*   [ ] Owner should be able to list an `ACTIVE_AVAILABLE` parcel for sale.
*   [ ] Should change the parcel state to `ACTIVE_LISTED` upon successful listing.
*   [ ] Should set the `listPrice` and `listExpiry` correctly on the parcel.
*   [ ] Should emit a `Listed` event with correct data.
*   [ ] Owner should be able to cancel an active listing.
*   [ ] Anyone should be able to cancel an expired listing.
*   [ ] Should change parcel state back to `ACTIVE_AVAILABLE` after cancelling a listing.
*   [ ] Should emit a `ListingCancelled` event.
*   [ ] Should revert if a non-owner tries to list a parcel (`NotOwner`).
*   [ ] Should revert when listing a parcel that is not `ACTIVE_AVAILABLE` (`InvalidState`).
*   [ ] Should revert if listing price is zero or exceeds `MAX_PRICE_POL` (`PriceTooHigh`).
*   [ ] Should revert if listing duration is zero or exceeds `maxListDuration` (`InvalidParam`).
*   [ ] Should revert if the transaction deadline has passed (`TransactionExpired`).
*   [ ] Should revert if a non-owner tries to cancel a non-expired listing (`Unauthorized`).
*   [ ] Should revert when cancelling a listing on a parcel that is not currently listed (`NotListed`).

### 7. Buying Listed Parcels
*   [ ] A user should be able to buy a listed parcel for the exact asking price.
*   [ ] Ownership of the NFT should be transferred to the buyer.
*   [ ] Seller's credits should increase by `price - fee`.
*   [ ] Fee recipient's credits should increase by the calculated fee.
*   [ ] Parcel state should change back to `ACTIVE_AVAILABLE` after purchase.
*   [ ] Should correctly apply `minFeePOL` if the calculated percentage fee is too low.
*   [ ] Should emit a `Purchased` event with the correct data.
*   [ ] Should revert if the buyer is also the seller (`Unauthorized`).
*   [ ] Should revert if the listing has expired (`ListingExpired`).
*   [ ] Should revert if the parcel is not in the `ACTIVE_LISTED` state (`NotListed`).
*   [ ] Should revert if the buyer's `maxPrice` is less than the actual `listPrice` (`PriceTooHigh`).
*   [ ] Should revert if the POL `transferFrom` fails (`POL_TransferFail`).
*   [ ] Should revert if the POL `transferFrom` results in an inconsistent balance change (`POL_TransferInconsistency`).
*   [ ] Should revert if the transaction deadline has passed (`TransactionExpired`).

### 8. Making Offers
*   [ ] A user should be able to make an offer on an `ACTIVE_AVAILABLE` parcel.
*   [ ] The offered amount should be escrowed by the contract.
*   [ ] Should emit an `OfferMade` event with the correct data.
*   [ ] A user should be able to outbid a previous offer by at least 5%.
*   [ ] When an offer is outbid, the previous bidder's funds should be returned to their credits.
*   [ ] The offerer should be able to cancel their own active offer.
*   [ ] The parcel owner should be able to cancel an active offer on their parcel.
*   [ ] Anyone should be able to cancel an expired offer.
*   [ ] Upon cancellation, the offerer's escrowed funds should be returned to their credits.
*   [ ] Should emit an `OfferCancelled` event with the correct data.
*   [ ] Should revert if the parcel owner tries to make an offer on their own parcel (`Unauthorized`).
*   [ ] Should revert when making an offer on a parcel that is not `ACTIVE_AVAILABLE` (`InvalidState`).
*   [ ] Should revert if the offer amount is zero or exceeds `MAX_PRICE_POL` (`PriceTooHigh`).
*   [ ] Should revert if the offer expiry is too soon (<= block.timestamp + 60) (`InvalidParam`).
*   [ ] Should revert if an offer is too low to outbid a previous active offer (`OfferTooLow`).
*   [ ] Should revert if a non-owner/non-bidder tries to cancel an unexpired offer (`Unauthorized`).
*   [ ] Should revert when cancelling an offer on a parcel with no active offer (`NoActiveOffer`).
*   [ ] Should revert if the transaction deadline for making an offer has passed (`TransactionExpired`).

### 9. Accepting Offers
*   [ ] Owner should be able to accept an active offer on an `ACTIVE_AVAILABLE` parcel.
*   [ ] Owner should be able to accept an active offer on an `ACTIVE_LISTED` parcel, cancelling the listing.
*   [ ] Upon acceptance, ownership of the NFT should be transferred to the offerer.
*   [ ] Seller's credits should be increased by `amount - fee` from the escrowed funds.
*   [ ] Fee recipient's credits should be increased by the calculated fee.
*   [ ] Should clear any active rent proposals on the parcel when an offer is accepted.
*   [ ] Should emit an `OfferAccepted` event with the correct data.
*   [ ] Should revert if a non-owner tries to accept an offer (`NotOwner`).
*   [ ] Should revert when accepting an offer on a parcel in an invalid state (e.g., rented) (`InvalidState`).
*   [ ] Should revert if there is no active offer to accept (`NoActiveOffer`).
*   [ ] Should revert if the offer has already expired (`OfferExpired`).
*   [ ] Should revert if the transaction deadline has passed (`TransactionExpired`).

### 10. Proposing Rentals
*   [ ] A user should be able to propose a rental on an `ACTIVE_AVAILABLE` parcel.
*   [ ] The total rent amount (`dailyRate * daysCount`) should be escrowed by the contract.
*   [ ] Should emit a `RentProposed` event with correct data.
*   [ ] A user should be able to outbid a previous rent proposal by at least 5% of the total amount.
*   [ ] When a rent proposal is outbid, the previous proposer's funds are returned to their credits.
*   [ ] The proposer should be able to cancel their own active rent proposal.
*   [ ] The parcel owner should be able to cancel an active rent proposal.
*   [ ] Anyone should be able to cancel an expired rent proposal.
*   [ ] Upon cancellation, the proposer's escrowed funds are returned to their credits.
*   [ ] Should emit a `RentCancelled` event with the correct data.
*   [ ] Should revert if the owner tries to propose a rental on their own parcel (`Unauthorized`).
*   [ ] Should revert if the parcel is not `ACTIVE_AVAILABLE` (`InvalidState`).
*   [ ] Should revert if `daysCount` is 0 or exceeds `maxRentDays` (`InvalidParam`).
*   [ ] Should revert if the calculated rental period would cause `rentalExpiry` to overflow `uint64` (`InvalidParam`).
*   [ ] Should revert if proposal expiry is too soon (`InvalidParam`).
*   [ ] Should revert if the outbid amount is too low (`RentTooLow`).
*   [ ] Should revert when cancelling a rental proposal when none exists (`NoActiveRentProposal`).
*   [ ] Should revert if the transaction deadline for proposing rent has passed (`TransactionExpired`).

### 11. Accepting Rental Proposals
*   [ ] Owner should be able to accept an active rent proposal on an `ACTIVE_AVAILABLE` parcel.
*   [ ] Should change the parcel state to `ACTIVE_RENTED`.
*   [ ] Should correctly set the `tenant` address and `rentalExpiry` timestamp.
*   [ ] Owner's credits should be increased by `totalAmount - fee`.
*   [ ] Fee recipient's credits should be increased by the calculated fee.
*   [ ] Should clear any active sale offers on the parcel when a rental is accepted.
*   [ ] Should emit a `RentAccepted` event with correct data.
*   [ ] Should revert if a non-owner tries to accept a rent proposal (`NotOwner`).
*   [ ] Should revert if the parcel is not `ACTIVE_AVAILABLE` (`InvalidState`).
*   [ ] Should revert if there is no active rent proposal to accept (`NoActiveRentProposal`).
*   [ ] Should revert if the rent proposal has already expired (`RentExpired`).
*   [ ] Should revert if the transaction deadline has passed (`TransactionExpired`).

### 12. Managing Active Rentals
*   [ ] The tenant should be able to end their rental early.
*   [ ] Anyone should be able to end a rental after its `rentalExpiry` has passed.
*   [ ] Ending a rental should change the parcel state back to `ACTIVE_AVAILABLE`.
*   [ ] Ending a rental should clear the `tenant` address and `rentalExpiry`.
*   [ ] Should emit a `RentEnded` event.
*   [ ] Should revert if a non-tenant tries to end a rental before it has expired (`Unauthorized`).
*   [ ] Should revert when trying to end a rental on a parcel that is not in the `ACTIVE_RENTED` state (`InvalidState`).

### 13. Metadata Updates
*   [ ] The owner should be able to update metadata on an available or listed parcel.
*   [ ] The tenant should be able to update metadata on a rented parcel.
*   [ ] Should correctly update the `url`, `mediaUrl`, `name`, and `description` fields.
*   [ ] Should emit a `MetadataUpdated` event.
*   [ ] Should revert if a non-owner tries to update metadata on a non-rented parcel (`NotOwner`).
*   [ ] Should revert if a non-tenant tries to update metadata on a rented parcel (`Unauthorized`).
*   [ ] Should revert if `url` string length exceeds 256 bytes (`InvalidParam`).
*   [ ] Should revert if `mediaUrl` string length exceeds 256 bytes (`InvalidParam`).
*   [ ] Should revert if `name` string length exceeds 128 bytes (`InvalidParam`).
*   [ ] Should revert if `description` string length exceeds 512 bytes (`InvalidParam`).

### 14. Credit Management & Withdrawals
*   [ ] A user should be able to withdraw their entire available credit balance.
*   [ ] A user should be able to withdraw a partial amount of their available credits.
*   [ ] Should correctly decrease the user's credit balance after withdrawal.
*   [ ] Should emit a `CreditsWithdrawn` event.
*   [ ] The underlying POL `transfer` to the user should succeed.
*   [ ] Should revert if a user tries to withdraw more credits than they have (`InvalidParam`).
*   [ ] Should revert if a user with a balance tries to withdraw a zero amount (`InvalidParam`).
*   [ ] Should revert if the POL `transfer` call fails (`POL_TransferFail`).

### 15. View Functions & ERC721 Compliance
*   [ ] `ownerOf` should return the correct owner of a minted token.
*   [ ] `ownerOf` should revert for a token that has not been minted (`NotMinted`).
*   [ ] `balanceOf` should return the correct token count for an owner.
*   [ ] `balanceOf` should revert if queried for the zero address (`ZeroAddressQuery`).
*   [ ] `getParcel` should return all parcel data accurately for a given token ID.
*   [ ] `tokenURI` should return an empty string.
*   [ ] Calling `transferFrom` should revert with `TransfersDisabled`.
*   [ ] Calling `safeTransferFrom` (both overloads) should revert with `TransfersDisabled`.
*   [ ] Calling `approve` should revert with `TransfersDisabled`.
*   [ ] Calling `setApprovalForAll` should revert with `TransfersDisabled`.
*   [ ] `getApproved` should always return the zero address.
*   [ ] `isApprovedForAll` should always return false.

### 16. Internal Mechanics & Edge Cases
*   [ ] `_clearIfExpiredListing` should correctly transition an expired listing to available state.
*   [ ] `_clearIfExpiredListing` should do nothing for a non-expired listing or non-listed parcel.
*   [ ] `_calculateFinalFee` should correctly return `minFeePOL` when the calculated fee is below the minimum.
*   [ ] `_calculateFinalFee` should correctly cap the fee at the total `amount` if the fee would be larger.
*   [ ] The `exec` dispatcher should revert if an invalid `op` code is provided (`InvalidParam`).
*   [ ] All internal POL transfers should revert if the contract's balance delta does not match the transferred amount.