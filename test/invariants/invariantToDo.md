Add these 2 they are to insure that if a owner merges or subdivides that ALL offers get refunded expired non expired  , rental and unsol
---

### **Invariant 1: Subdivision Bid Neutrality**

This invariant states that the subdivision process is "neutral" to the bid state—it perfectly clears and refunds all associated bids, leaving the contract's accounting whole.

*   **State Invariant:**
    Upon the successful completion of a `_subdivideParcel(parentTokenId)` transaction, the storage slots `offers[parentTokenId]` and `rentProposals[parentTokenId]` are guaranteed to be cleared to their default zero-state. It is impossible for a subdivided parcel to have lingering bid data.

*   **Conservation of Value Invariant:**
    For any successful `_subdivideParcel(parentTokenId)` operation, the total DAI amount held in escrow for all active and expired bids on `parentTokenId` immediately prior to the call is precisely equal to the net increase in the `credits` balances of the respective bidders immediately after the call. No value from bids is lost or diverted.

---

### **Invariant 2: Merge Bid Neutrality**

This invariant generalizes the first, stating that the merge process perfectly clears and refunds all bids from all constituent parcels.

*   **State Invariant:**
    Upon the successful completion of a `_mergeParcels(T1, T2, T3, T4)` transaction, the storage slots `offers[T_i]` and `rentProposals[T_i]` for each of the four input token IDs (`i` from 1 to 4) are guaranteed to be cleared to their default zero-state.

*   **Conservation of Value Invariant:**
    For any successful `_mergeParcels(T1, T2, T3, T4)` operation, the total DAI amount held in escrow for all active and expired bids summed across all four input parcels (`T1` through `T4`) immediately prior to the call is precisely equal to the total net increase in the `credits` balances of the respective bidders immediately after the call.


    _______________
    if a rental proposal is replaced by a higher one the previos highest rental proposal should be refunded 