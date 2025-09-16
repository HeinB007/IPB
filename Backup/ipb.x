
// SPDX-License-Identifier: MIT
pragma solidity 0.8.30;

interface IERC20 {
    function transfer(address to, uint256 amount) external returns (bool);
    function transferFrom(address from,address to,uint256 amount) external returns (bool);
    function balanceOf(address account) external view returns (uint256);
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
    error DAI_TransferFail();
    error LockActive();
    error LockExpired();
    error InvalidLock();
    error UserLocked();
    error AssetLocked();
    error MustUseGroupUnlock();
    error ContractPaused();
    error NotMinted();
    error ZeroAddressQuery();
    error TokenIdOverflow();
    error TransactionExpired();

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
        _lockUserAndAsset(msg.sender, tokenId, op, false);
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
                op == 15 || // _withdrawCredits
                op == 20 || // _unlockIfExpired
                op == 23    // _unlockMergeIfExpired
            );
            if (!isSafeOp) revert ContractPaused();
        }
        _;
    }

    // ========= Constants / Config =========
    uint256 public constant MAX_COORD = 8192;
    uint256 public constant GENESIS_TOKEN_ID = 1;
    uint256 public constant MAX_PRICE_DAI = 1_000_000e18;
    address public constant DAI = 0x6B175474E89094C44Da98b954EedeAC495271d0F;
    address public feeRecipient;
    uint16  public saleFeeBps;
    uint16  public rentFeeBps;
    uint16  public offerFeeBps;
    uint256 public mergeFeeDAI;
    uint256 public subdivideFeeDAI;
    uint256 public minFeeDAI;
    uint16  public constant minParcelPrice=5;
    uint32  public constant OP_LOCK_SECS = 5 minutes;
    uint64  public maxListDuration;
    uint64  public maxRentDays;
    bool    public paused;

    // ========= ERC721 storage =========
    mapping(uint256 => address) internal _ownerOf;
    mapping(address => uint256) internal _balanceOf;

    // ========= Parcel state =========
    enum State { NONE, ACTIVE_AVAILABLE, ACTIVE_LISTED, ACTIVE_RENTED, SUBDIVIDING, MERGING, INACTIVE_SUBDIVIDED, INACTIVE_MERGED }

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
    mapping(address => uint256) public pendingOpFees;

    // ========= Token ID counter =========
    uint256 public nextTokenId;

    // ========= Unified Concurrency Locks =========
    struct AssetLock {
        address holder;
        uint64 expiry;
        uint8 op;
        uint256 groupId;
    }
    mapping(uint256 => AssetLock) public assetLocks;
    mapping(address => uint8) public userActiveOp;

    // ========= Events =========
    event Transfer(address indexed from, address indexed to, uint256 indexed tokenId);
    event AdminTransferred(address indexed previousAdmin, address indexed newAdmin);
    event SubdivisionInitiated(uint256 indexed tokenId, address indexed holder, uint256 expiry);
    event Subdivided(uint256 indexed parentId, uint256 c1, uint256 c2, uint256 c3, uint256 c4);
    event MergeInitiated(uint256 indexed a, uint256 indexed b, uint256 indexed c, uint256 d, uint256 expiry);
    event Merged(uint256 indexed parentId, uint256 a, uint256 b, uint256 c, uint256 d);
    event OperationUnlocked(uint256 indexed tokenId, uint8 op);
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
    event MediaUpdated(uint256 indexed tokenId, string url, string mediaUrl);
    event NameUpdated(uint256 indexed tokenId, string name_, string description_);
    event CreditsWithdrawn(address indexed to, uint256 amount);
    event FeesUpdated(uint16 saleFeeBps, uint16 rentFeeBps, uint16 offerFeeBps, uint256 subdivideFeeDAI, uint256 mergeFeeDAI);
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
        minFeeDAI = 20e18;
        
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
        if (op == 1) { _initSubdivide(abi.decode(data, (uint256)));
        } else if (op == 2) { _confirmSubdivide(abi.decode(data, (uint256)));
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
        } else if (op == 13) { (uint256 tokenId, string memory url_, string memory media_) = abi.decode(data, (uint256, string, string)); _updateMedia(tokenId, url_, media_);
        } else if (op == 14) { (uint256 tokenId, string memory name_, string memory desc_) = abi.decode(data, (uint256, string, string)); _updateNameDesc(tokenId, name_, desc_);
        } else if (op == 15) { _withdrawCredits(abi.decode(data, (uint256)));
        } else if (op == 20) { _unlockIfExpired(abi.decode(data, (uint256)));
        } else if (op == 21) { (uint256 a, uint256 b, uint256 c, uint256 d) = abi.decode(data, (uint256, uint256, uint256, uint256)); _initMerge(a,b,c,d);
        } else if (op == 22) { (uint256 a, uint256 b, uint256 c, uint256 d) = abi.decode(data, (uint256, uint256, uint256, uint256)); _confirmMerge(a,b,c,d);
        } else if (op == 23) { (uint256 a, uint256 b, uint256 c, uint256 d) = abi.decode(data, (uint256, uint256, uint256, uint256)); _unlockMergeIfExpired(a,b,c,d);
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

    // ========= Admin Functions =========
    function adminSetFees(uint16 sBps, uint16 rBps, uint16 oBps, uint256 sFee, uint256 mFee) external onlyAdmin {
        _adminSetFees(sBps, rBps, oBps, sFee, mFee);
    }

    function adminSetFeeRecipient(address fr) external onlyAdmin {
        _adminSetFeeRecipient(fr);
    }

    function adminSetMinFee(uint256 newMinFee) external onlyAdmin {
        _adminSetMinFee(newMinFee);
    }

    function adminTogglePause() external onlyAdmin {
        _adminTogglePause();
    }

    function adminSetDurations(uint64 _maxList, uint64 _maxRent) external onlyAdmin {
        _adminSetDurations(_maxList, _maxRent);
    }

    function adminSweepToken(address token, address to, uint256 amount) external onlyAdmin {
        _adminSweepToken(token, to, amount);
    }

    function emergencyUnlock(uint256 tokenId) external onlyAdmin {
        _emergencyUnlock(tokenId);
    }

    function emergencyUnlockMerge(uint256 a, uint256 b, uint256 c, uint256 d) external onlyAdmin {
        _emergencyUnlockMerge(a, b, c, d);
    }
    // ========= Subdivision: two-phase with unified prechecks =========

    function _initSubdivide(uint256 tokenId) internal {
        uint256 orphanedFee = pendingOpFees[msg.sender];
        if (orphanedFee > 0) {
            if (userActiveOp[msg.sender] != 0) revert LockActive(); // Still in a real lock
            pendingOpFees[msg.sender] = 0;
            credits[msg.sender] += orphanedFee;
        }

        // CHECKS FIRST: Validate the operation before any state changes
        (address o,,,,,) = _precheckSubdivide(tokenId, true);
        
        // EFFECTS SECOND: Lock assets and update state
        _lockUserAndAsset(msg.sender, tokenId, 1, true);
        
        parcels[tokenId].state = uint8(State.SUBDIVIDING);
        parcels[tokenId].lastUpdated = uint64(block.timestamp);
        
        // INTERACTIONS LAST: Pull DAI only after all validation and state changes
        if (subdivideFeeDAI > 0) {
            _pullDAI(msg.sender, subdivideFeeDAI);
            pendingOpFees[msg.sender] = subdivideFeeDAI;
        }
        
        emit SubdivisionInitiated(tokenId, o, assetLocks[tokenId].expiry);
    }

    function _confirmSubdivide(uint256 tokenId) internal {
        (address o, uint32 x1, uint32 y1, uint32 x2, uint32 y2, uint32 w) = _precheckSubdivide(tokenId, false);
        
        uint256 fee = pendingOpFees[o];
        if (fee > 0) {
            pendingOpFees[o] = 0;
            credits[feeRecipient] += fee;
        }

        _clearSingleLock(o, tokenId);
        
        parcels[tokenId].state = uint8(State.INACTIVE_SUBDIVIDED);
        _burn(tokenId);

        uint256 firstNewId = nextTokenId;
        if (firstNewId > type(uint256).max - 4) revert TokenIdOverflow();
        nextTokenId = firstNewId + 4;

        uint32 midX = x1 + (w >> 1); uint32 midY = y1 + (w >> 1);
        _mint(o, firstNewId); parcels[firstNewId] = _newParcel(x1,  y1,  midX, midY);
        _mint(o, firstNewId + 1); parcels[firstNewId + 1] = _newParcel(midX, y1,  x2,   midY);
        _mint(o, firstNewId + 2); parcels[firstNewId + 2] = _newParcel(x1,  midY, midX, y2);
        _mint(o, firstNewId + 3); parcels[firstNewId + 3] = _newParcel(midX, midY, x2,   y2);
        emit Subdivided(tokenId, firstNewId, firstNewId + 1, firstNewId + 2, firstNewId + 3);
    }

    // ========= Merge: two-phase with unified prechecks =========

    function _initMerge(uint256 a, uint256 b, uint256 c, uint256 d) internal {
        uint256 orphanedFee = pendingOpFees[msg.sender];
        if (orphanedFee > 0) {
            if (userActiveOp[msg.sender] != 0) revert LockActive();
            pendingOpFees[msg.sender] = 0;
            credits[msg.sender] += orphanedFee;
        }

        uint256[4] memory ids = [a,b,c,d];
        
        // CHECKS FIRST: Validate the operation before any state changes
        (address o,,,) = _precheckMerge(ids, true);
        if (o != msg.sender) revert NotOwner();
        
        // EFFECTS SECOND: Lock assets and update state
        _lockUserAndQuadAsset(msg.sender, ids, 21);
        
        uint64 expiry = assetLocks[a].expiry;
        for (uint256 i; i < 4; ) {
            parcels[ids[i]].state = uint8(State.MERGING);
            parcels[ids[i]].lastUpdated = uint64(block.timestamp);
            unchecked { ++i; }
        }
        
        // INTERACTIONS LAST: Pull DAI only after all validation and state changes
        if (mergeFeeDAI > 0) {
            _pullDAI(msg.sender, mergeFeeDAI);
            pendingOpFees[msg.sender] = mergeFeeDAI;
        }
        
        emit MergeInitiated(a,b,c,d, expiry);
    }

    function _confirmMerge(uint256 a, uint256 b, uint256 c, uint256 d) internal {
        uint256[4] memory ids = [a,b,c,d];
        (address o, uint32 minX, uint32 minY, uint32 w) = _precheckMerge(ids, false);
        if (o != msg.sender) revert NotOwner();

        uint256 fee = pendingOpFees[o];
        if (fee > 0) {
            pendingOpFees[o] = 0;
            credits[feeRecipient] += fee;
        }
        
        for (uint256 i; i < 4; ) {
            uint256 id = ids[i];
            parcels[id].state = uint8(State.INACTIVE_MERGED);
            _burn(id);
            unchecked { ++i; }
        }
        
        _clearLocks(o, ids);
        
        if (nextTokenId == type(uint256).max) revert TokenIdOverflow();
        uint256 parentId = nextTokenId++;
        _mint(o, parentId);
        parcels[parentId] = _newParcel(minX, minY, minX + (w << 1), minY + (w << 1));
        emit Merged(parentId, a, b, c, d);
    }

    function _unlockIfExpired(uint256 tokenId) internal {
        AssetLock memory L = assetLocks[tokenId];
        if (L.holder == address(0)) revert InvalidLock();
        if (L.groupId != 0) revert MustUseGroupUnlock();
        if (L.expiry <= 1 || L.expiry > block.timestamp) revert InvalidState();
        
        uint256 fee = pendingOpFees[L.holder];
        if (fee > 0) {
            pendingOpFees[L.holder] = 0;
            credits[L.holder] += fee;
        }

        uint8 op = L.op;
        State expectedState;
        if (op == 1) { expectedState = State.SUBDIVIDING; }
        else if (op == 21) { expectedState = State.MERGING; }
        else { revert InvalidLock(); }

        ParcelData storage p = parcels[tokenId];
        if (p.state != uint8(expectedState)) revert InvalidState();

        p.state = uint8(State.ACTIVE_AVAILABLE);
        p.lastUpdated = uint64(block.timestamp);
        
        _clearSingleLock(L.holder, tokenId);

        emit OperationUnlocked(tokenId, op);
    }

    function _unlockMergeIfExpired(uint256 a, uint256 b, uint256 c, uint256 d) internal {
        uint256[4] memory ids = [a,b,c,d];
        AssetLock memory L0 = assetLocks[a];

        if (L0.holder == address(0) || L0.op != 21 || L0.expiry > block.timestamp) revert InvalidLock();
        for (uint256 i = 1; i < 4; i++) {
            AssetLock memory L = assetLocks[ids[i]];
            if (L.holder != L0.holder || L.op != 21 || L.expiry > block.timestamp) revert InvalidLock();
        }

        uint256 fee = pendingOpFees[L0.holder];
        if (fee > 0) {
            pendingOpFees[L0.holder] = 0;
            credits[L0.holder] += fee;
        }

        for (uint256 i = 0; i < 4; ) {
            uint256 id = ids[i];
            if (parcels[id].state == uint8(State.MERGING)) {
                parcels[id].state = uint8(State.ACTIVE_AVAILABLE);
                parcels[id].lastUpdated = uint64(block.timestamp);
                emit OperationUnlocked(id, 21);
            }
            unchecked { ++i; }
        }
        
        _clearLocks(L0.holder, ids);
    }

    // ========= Marketplace =========
    function _list(uint256 tokenId, uint120 price, uint64 duration, uint256 deadline) internal withLock(tokenId, 3) {
        if (block.timestamp > deadline) revert TransactionExpired();
        if (duration == 0 || duration > maxListDuration) revert InvalidParam();

        if (price == 0 || price > MAX_PRICE_DAI) revert PriceTooHigh();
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
        ParcelData storage p = parcels[tokenId];
        if (p.listPrice > maxPrice) revert PriceTooHigh();
        if (p.state != uint8(State.ACTIVE_LISTED)) revert NotListed();
        if (p.listExpiry != 0 && p.listExpiry < block.timestamp) revert ListingExpired();
        address seller = ownerOf(tokenId);
        address buyer = msg.sender;
        uint256 price = uint256(p.listPrice);

        _pullDAI(buyer, price);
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
    }


function _makeOffer(uint256 tokenId, uint128 amount, uint64 expiry, uint256 deadline) internal withLock(tokenId, 6) {
        if (block.timestamp > deadline) revert TransactionExpired();
        _clearIfExpiredListing(tokenId);
        if (amount == 0 || amount > MAX_PRICE_DAI) revert PriceTooHigh();
        if (expiry <= block.timestamp + 60) revert InvalidParam();
        ParcelData storage p = parcels[tokenId];
        if (p.state != uint8(State.ACTIVE_AVAILABLE)) revert InvalidState();
        
        uint256 fee = (uint256(amount) * offerFeeBps) / 10_000;
        if (fee == 0 && amount > 0 && offerFeeBps > 0) { fee = 1; }

        Offer storage cur = offers[tokenId];
        if (cur.buyer != address(0)) {
            if (cur.expiry > block.timestamp) {
                uint256 minNext = (uint256(cur.amount) * 110) / 100;
                if (amount < minNext) revert OfferTooLow();
            }
            credits[cur.buyer] += cur.amount;
        }

        uint256 totalPullAmount = uint256(amount) + fee;
        _pullDAI(msg.sender, totalPullAmount);

        if (fee > 0) credits[feeRecipient] += fee;
        
        offers[tokenId] = Offer({ buyer: msg.sender, amount: amount, expiry: expiry });
        emit OfferMade(tokenId, msg.sender, amount, fee, expiry);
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
        credits[b] += amt;
        emit OfferCancelled(tokenId, b, amt);
    }

    function _acceptOffer(uint256 tokenId, uint256 deadline) internal {
        if (block.timestamp > deadline) revert TransactionExpired();
        address seller = ownerOf(tokenId);
        if (seller != msg.sender) revert NotOwner();
        _lockUserAndAsset(seller, tokenId, 8, false);

        ParcelData storage p = parcels[tokenId];
        if (!(p.state == uint8(State.ACTIVE_AVAILABLE) || p.state == uint8(State.ACTIVE_LISTED))) {
            _clearSingleLock(seller, tokenId);
            revert InvalidState();
        }
        Offer storage cur = offers[tokenId];
        if (cur.buyer == address(0)) {
            _clearSingleLock(seller, tokenId);
            revert NoActiveOffer();
        }
        if (cur.expiry <= block.timestamp) {
            _clearSingleLock(seller, tokenId);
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
        _clearSingleLock(seller, tokenId);
    }

    // ========= Rentals =========
    function _proposeRent(uint256 tokenId, uint128 dailyRate, uint64 daysCount, uint64 expiry, uint256 deadline) internal withLock(tokenId, 9) {
        if (block.timestamp > deadline) revert TransactionExpired();
        _clearIfExpiredListing(tokenId);
        if (daysCount == 0 || daysCount > maxRentDays) revert InvalidParam();
        if (expiry <= block.timestamp + 60) revert InvalidParam();
        ParcelData storage p = parcels[tokenId];
        if (p.state != uint8(State.ACTIVE_AVAILABLE)) revert InvalidState();
        uint256 total = uint256(dailyRate) * uint256(daysCount);
        if (total > MAX_PRICE_DAI) revert PriceTooHigh();
        
        RentProposal storage rp = rentProposals[tokenId];
        if (rp.proposer != address(0) && rp.expiry > block.timestamp) {
            uint256 minNext = (uint256(rp.totalAmount) * 110) / 100;
            if (total < minNext) revert RentTooLow();
        }

        _pullDAI(msg.sender, total);

        if (rp.proposer != address(0) && rp.expiry > block.timestamp) {
            credits[rp.proposer] += rp.totalAmount;
        }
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
        credits[pr] += amt;
        emit RentCancelled(tokenId, pr, amt);
    }

    function _acceptRentProposal(uint256 tokenId, uint256 deadline) internal {
        if (block.timestamp > deadline) revert TransactionExpired();
        address o = ownerOf(tokenId);
        if (o != msg.sender) revert NotOwner();
        _lockUserAndAsset(o, tokenId, 11, false);

        ParcelData storage p = parcels[tokenId];
        if (p.state != uint8(State.ACTIVE_AVAILABLE)) {
            _clearSingleLock(o, tokenId);
            revert InvalidState();
        }
        RentProposal storage rp = rentProposals[tokenId];
        if (rp.proposer == address(0)) {
            _clearSingleLock(o, tokenId);
            revert NoActiveRentProposal();
        }
        if (rp.expiry <= block.timestamp) {
            _clearSingleLock(o, tokenId);
            revert RentExpired();
        }

        uint256 total = uint256(rp.totalAmount);
        uint256 fee = _calculateFinalFee(total, rentFeeBps);

        uint256 toOwner = total - fee;
        credits[o] += toOwner;
        if (fee > 0) credits[feeRecipient] += fee;
        p.state = uint8(State.ACTIVE_RENTED);
        p.tenant = rp.proposer;
        p.rentalExpiry = uint64(block.timestamp + (uint256(rp.daysCount) * 1 days));
        p.lastUpdated = uint64(block.timestamp);
        address tenant = rp.proposer;
        delete rentProposals[tokenId];
        
        emit RentAccepted(tokenId, o, tenant, total, p.rentalExpiry, fee);
        _clearSingleLock(o, tokenId);
    }

    function _endRental(uint256 tokenId) internal {
        ParcelData storage p = parcels[tokenId];
        if (p.state != uint8(State.ACTIVE_RENTED)) revert InvalidState();
        if (p.rentalExpiry > block.timestamp) revert InvalidState();
        p.state = uint8(State.ACTIVE_AVAILABLE);
        p.tenant = address(0);
        p.rentalExpiry = 0;
        p.lastUpdated = uint64(block.timestamp);
        emit RentEnded(tokenId);
    }

    // ========= Media / Metadata =========
    function _updateMedia(uint256 tokenId, string memory url_, string memory media_) internal {
        if (bytes(url_).length > 256) revert InvalidParam();
        if (bytes(media_).length > 256) revert InvalidParam();

        address o = ownerOf(tokenId);
        ParcelData storage p = parcels[tokenId];
        if (msg.sender != o) {
            if (p.state != uint8(State.ACTIVE_RENTED) || p.tenant != msg.sender) revert Unauthorized();
        }
        p.url = url_;
        p.mediaUrl = media_;
        p.lastUpdated = uint64(block.timestamp);
        emit MediaUpdated(tokenId, url_, media_);
    }

    function _updateNameDesc(uint256 tokenId, string memory name_, string memory desc_) internal {
        if (bytes(name_).length > 128) revert InvalidParam();
        if (bytes(desc_).length > 512) revert InvalidParam();
        
        address o = ownerOf(tokenId);
        if (o != msg.sender) revert NotOwner();
        parcels[tokenId].name = name_;
        parcels[tokenId].description = desc_;
        parcels[tokenId].lastUpdated = uint64(block.timestamp);
        emit NameUpdated(tokenId, name_, desc_);
    }

    function _withdrawCredits(uint256 amount) internal {
        uint256 bal = credits[msg.sender];
        if (amount == 0) amount = bal;
        if (amount == 0 || amount > bal) revert InvalidParam();
        
        credits[msg.sender] = 0;
        
        bool success = _pushDAI(msg.sender, amount);
        
        if (!success) {
            credits[msg.sender] = bal; 
            revert DAI_TransferFail();
        }

        credits[msg.sender] = bal - amount;
        emit CreditsWithdrawn(msg.sender, amount);
    }

    // ========= Admin =========
    function _adminSetFees(uint16 sBps, uint16 rBps, uint16 oBps, uint256 sFee, uint256 mFee) internal onlyAdmin {
        if (sBps > 5000 || rBps > 5000 || oBps > 1000) revert InvalidParam();
        saleFeeBps = sBps; rentFeeBps = rBps; offerFeeBps = oBps; subdivideFeeDAI = sFee; mergeFeeDAI = mFee;
        emit FeesUpdated(sBps, rBps, oBps, sFee, mFee);
    }

    function _adminSetMinFee(uint256 newMinFee) internal onlyAdmin {
        minFeeDAI = newMinFee;
        emit MinFeeUpdated(newMinFee);
    }

    function _adminSetFeeRecipient(address fr) internal onlyAdmin {
        if (fr == address(0)) revert ZeroAddress();
        feeRecipient = fr;
        emit FeeRecipientUpdated(fr);
    }


    function _emergencyUnlock(uint256 tokenId) internal onlyAdmin {
        AssetLock memory L = assetLocks[tokenId];
        if (L.holder == address(0)) revert InvalidLock();
        if (L.groupId != 0) revert MustUseGroupUnlock();

        uint256 fee = pendingOpFees[L.holder];
        if (fee > 0) {
            pendingOpFees[L.holder] = 0;
            credits[L.holder] += fee;
        }

        ParcelData storage p = parcels[tokenId];
        uint8 s = p.state;
        if (s == uint8(State.SUBDIVIDING)) {
            p.state = uint8(State.ACTIVE_AVAILABLE);
            _clearSingleLock(L.holder, tokenId);
            emit EmergencyUnlocked(tokenId, s);
        } else {
            revert InvalidState();
        }
    }
    
    function _emergencyUnlockMerge(uint256 a, uint256 b, uint256 c, uint256 d) internal onlyAdmin {
        uint256[4] memory ids = [a, b, c, d];
        AssetLock memory L0 = assetLocks[a];
        if (L0.holder == address(0) || L0.op != 21) revert InvalidLock();

        uint256 fee = pendingOpFees[L0.holder];
        if (fee > 0) {
            pendingOpFees[L0.holder] = 0;
            credits[L0.holder] += fee;
        }

        for (uint i = 0; i < 4; i++) {
            ParcelData storage p = parcels[ids[i]];
            if (p.state == uint8(State.MERGING)) {
                p.state = uint8(State.ACTIVE_AVAILABLE);
                emit EmergencyUnlocked(ids[i], uint8(State.MERGING));
            }
        }
        _clearLocks(L0.holder, ids);
    }

    function _adminTogglePause() internal onlyAdmin {
        paused = !paused;
        emit Paused(paused);
    }

    function _adminSetDurations(uint64 _maxList, uint64 _maxRent) internal onlyAdmin {
        maxListDuration = _maxList;
        maxRentDays = _maxRent;
        emit DurationsUpdated(_maxList, _maxRent);
    }

    function _adminSweepToken(address token, address to, uint256 amount) internal onlyAdmin {
        if (token == DAI) revert InvalidParam();
        if (to == address(0)) revert ZeroAddress();
        if (amount == 0) {
            amount = IERC20(token).balanceOf(address(this));
        }
        _safeSweepCall(token, to, amount);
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
    function _clearLocks(address holder, uint256[4] memory tokenIds) internal {
        uint256 groupId = assetLocks[tokenIds[0]].groupId;
        for (uint i = 0; i < 4; i++) {
            AssetLock memory L = assetLocks[tokenIds[i]];
            if (L.holder != holder || L.groupId != groupId) revert InvalidLock();
        }

        userActiveOp[holder] = 0;
        for (uint i = 0; i < 4; i++) {
            delete assetLocks[tokenIds[i]];
        }
    }

    function _clearSingleLock(address holder, uint256 tokenId) internal {
        userActiveOp[holder] = 0;
        delete assetLocks[tokenId];
    }

    function _lockUserAndAsset(address user, uint256 tokenId, uint8 op, bool isLongLived) internal {
        if (userActiveOp[user] != 0) revert UserLocked();
        if (assetLocks[tokenId].holder != address(0)) revert AssetLocked();
        uint64 expiry = isLongLived ? uint64(block.timestamp) + OP_LOCK_SECS : 1;
        userActiveOp[user] = op;
        assetLocks[tokenId] = AssetLock(user, expiry, op, 0);
    }

    function _lockUserAndQuadAsset(address user, uint256[4] memory tokenIds, uint8 op) internal {
        if (userActiveOp[user] != 0) revert UserLocked();
        userActiveOp[user] = op;
        uint64 expiry = uint64(block.timestamp) + OP_LOCK_SECS;
        uint256 groupId = tokenIds[0];
        for (uint i = 0; i < 4; i++) {
            if (assetLocks[tokenIds[i]].holder != address(0)) revert AssetLocked();
            assetLocks[tokenIds[i]] = AssetLock(user, expiry, op, groupId);
        }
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
            credits[buyer] += amount;
            emit OfferCancelled(tokenId, buyer, amount);
        }
    }

    function _refundAndClearRentProposal(uint256 tokenId) internal {
        RentProposal storage rp = rentProposals[tokenId];
        if (rp.proposer != address(0)) {
            uint128 totalAmount = rp.totalAmount; address proposer = rp.proposer;
            delete rentProposals[tokenId];
            credits[proposer] += totalAmount;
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
        uint256 fee = calculatedFee > minFeeDAI ? calculatedFee : minFeeDAI;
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

    function _expectedLockedState(uint8 op) internal pure returns (State s) {
        if (op == 1) return State.SUBDIVIDING;
        if (op == 21) return State.MERGING;
        return State.NONE;
    }

    function _precheckSubdivide(uint256 tokenId, bool isInit)
        internal view returns (address o, uint32 x1, uint32 y1, uint32 x2, uint32 y2, uint32 w)
    {
        o = ownerOf(tokenId);
        if (o != msg.sender) revert NotOwner();
        ParcelData memory p = parcels[tokenId];
        if (isInit) {
            if (p.state != uint8(State.ACTIVE_AVAILABLE)) revert InvalidState();
            if (_hasActiveBids(tokenId)) revert InvalidState();
        } else {
            AssetLock memory L = assetLocks[tokenId];
            if (L.op != 1 || L.holder != o) revert InvalidLock();
            if (L.expiry < block.timestamp) revert LockExpired();
            if (p.state != uint8(State.SUBDIVIDING)) revert InvalidState();
        }
        if (p.tenant != address(0) || p.rentalExpiry != 0) revert InvalidState();
        _validateCoords(p.x1, p.y1, p.x2, p.y2);
        x1 = p.x1; y1 = p.y1; x2 = p.x2; y2 = p.y2;
        w = x2 - x1;
        _validateSquarePow2Min(w, y2 - y1, 16);
    }

    function _precheckMerge(uint256[4] memory ids, bool isInit)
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
            if (isInit) {
                if (p.state != uint8(State.ACTIVE_AVAILABLE)) revert InvalidState();
                if (_hasActiveBids(id)) revert InvalidState();
            } else {
                AssetLock memory L = assetLocks[id];
                if (L.op != 21 || L.holder != o) revert InvalidLock();
                if (L.expiry < block.timestamp) revert LockExpired();
                if (p.state != uint8(State.MERGING)) revert InvalidState();
            }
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

    function _pullDAI(address from, uint256 amount) internal {
        if (amount == 0) return;
        bool ok = IERC20(DAI).transferFrom(from, address(this), amount);
        if (!ok) revert DAI_TransferFail();
    }

    function _pushDAI(address to, uint256 amount) internal returns (bool) {
        if (amount == 0) return true;
        return IERC20(DAI).transfer(to, amount);
    }

    function _safeSweepCall(address token, address to, uint256 amount) internal {
        (bool success, bytes memory data) = token.call(abi.encodeWithSelector(IERC20.transfer.selector, to, amount));
        if (!success || (data.length > 0 && !abi.decode(data, (bool)))) {
            emit SweepFailed(token, to, amount);
        }
    }
}