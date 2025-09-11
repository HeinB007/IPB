Todo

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