// SPDX-License-Identifier: BUSL-1.1
// Change Date: 2029-01-01
// Additional Use Grant: Non-commercial use permitted
pragma solidity 0.8.28;
// Interplanetary Billboard , Designed for Polygon PoS using native POL for gas and payments
contract IPBMaxV2 {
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
    error NativeTransferFail();
    error UserLocked();
    error AssetLocked();
    error ContractPaused();
    error NotMinted();
    error ZeroAddressQuery();
    error TokenIdOverflow();
    error TransactionExpired();
    error NotOnCanonicalGrid();
    error InvalidValue();
    error EOAOnly();
    error RecipientMustBeEOA();
    error AlreadyInitialized();
    error InitVersionTooLow();
    // ========= Legacy media-update errors and granular helpers =========
    error MediaUpdateAlreadyPending();
    error MediaUpdateRequestNotPending();
    error MediaUpdateExpired();
    error MediaUpdateNotExpired();
    error IncorrectMediaUpdateFee(uint256 expected, uint256 got);
    error MustHaveMediaUpdateAdminRole(address caller);
    error MediaUpdateZeroHash();

    // ========== Upgradeable init gating (no-OZ) ==========
    uint8 private _initVersion;

    modifier initializer() {
        if (_initVersion != 0) revert AlreadyInitialized();
        _initVersion = 1;
        _;
    }

    modifier reinitializer(uint8 newVersion) {
        if (newVersion <= _initVersion) revert InitVersionTooLow();
        _initVersion = newVersion;
        _;
    }

    bytes32 internal constant _ADMIN_SLOT = 0xb53127684a568b3173ae13b9f8a6016e243e63b6e8ee1178d6a717850b5d6103;
    bytes32 internal constant _IMPLEMENTATION_SLOT = 0x360894a13ba1a3210667c828492db98dca3e2076cc3735a920a3ca505d382bbc;

    // ========= Ownership/Admin =========
    // Business admin (NOT the Transparent Proxy's ProxyAdmin owner).
    address public admin;
    modifier onlyAdmin() { if (msg.sender != admin) revert Unauthorized(); _; }
    modifier onlyEOA() { if (msg.sender != tx.origin) revert EOAOnly(); _; }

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
            // Certain operations are considered "safe" during pause as they:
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
    uint256 public constant MAX_PRICE_NATIVE = 5_000_000e18; // 1 Million POL
    uint256 public constant MAX_NUM_PARCELS = 1048576;      // (8192 / 8) ^ 2
    uint32 public constant  MIN_PARCEL_SIZE = 8; // Smallest square side length
    address public feeRecipient;                 // All fees go to this address. Set in constructor.
    
    // Single moderation admin for media updates; can be rotated by admin if compromised.
    address public mediaUpdateAdmin;
    // Processing fee for media update requests (pull-payment via credits), default 0.5 POL.
    uint256 public mediaUpdateFeeNative;
    uint16  public saleFeeBps;               // Default set in initialize.
    uint16  public rentFeeBps;               // Default set in initialize.
    uint256 public mergeFeeNative; // Default: 0. Settable by admin.
    uint256 public subdivideFeeNative; // Default: 0. Settable by admin.
    // Non-refundable fee charged when creating an offer; credited to feeRecipient.
    uint256 public offerCreationFeeNative; // Default: 0. Settable by admin.
    uint256 public  minFeeNative; // Default set in initialize.
    uint256 public listingFeeNative; // Default: 1 POL. Settable by admin.
    uint256 public rentalProposalFeeNative; // Default: 1 POL. Settable by admin.
    uint64  public  maxListDuration; // Default set in initialize.
    uint64  public maxRentDays; // Default set in initialize.
    bool    public paused; //  Settable by admin.

    // ========= ERC721 storage =========
    mapping(uint256 => address) internal _ownerOf;      //Maps tokenId to owner addresses 
    mapping(address => uint256) internal _balanceOf;    //Returns how many tokens an address owns
    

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
        // Content integrity fingerprint for current metadata. Front-ends can compute
        // keccak256(abi.encode(url, mediaUrl, name, description)) and compare to this
        // value to validate that the on-chain fields match what they intend to render.
        // We store a 32-byte digest rather than arbitrary bytes to keep storage tight.
        bytes32 contentHash;
    }
    mapping(uint256 => ParcelData) internal parcels; //Maps parcelId to parcel data



    // ========= Offers / Rentals =========
    struct Offer { address buyer; uint128 amount; uint64 expiry; }
    mapping(uint256 => Offer) public offers;
    struct RentProposal { address proposer; uint128 totalAmount; uint128 dailyRate; uint64 daysCount; uint64 expiry; }
    mapping(uint256 => RentProposal) public rentProposals;

    // ========= Media update requests =========
    struct MediaUpdateRequest {
        // Who initiated the request; used for auth and for clearing persistent locks.
        address requester;
        // Absolute UNIX timestamp when this request becomes stale/invalid.
        uint64 expiry;
        // Proposed values (applied on approval).
        string imageURL;
        string siteURL;
        string name;
        string description;
        // Mandatory integrity hash for proposed payload; front end should send
        // keccak256(abi.encode(imageURL, siteURL, name, description)).
        bytes32 contentHash;
    }
    mapping(uint256 => MediaUpdateRequest) public mediaRequests;

    // ========= Internal accounting (pull payments) =========
    mapping(address => uint256) public credits;

    // ========= Escrow accounting (invariants) =========
    uint256 public totalOffersEscrowed;
    uint256 public totalRentEscrowed;

    // ========= Token ID counter =========
    uint256 public nextTokenId;
    uint256 public totalBurned;

    // ========= Event ID trackers (rent-only) =========
    // OfferId tracking removed to reduce bytecode size; subgraph can index by tokenId.
    uint256 public nextProposalId;
    mapping(uint256 => uint256) public currentProposalIdByParcel; // tokenId -> proposalId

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
    event AdminTransferInitiated(address indexed currentAdmin, address indexed pendingAdmin);
    event AdminTransferCancelled(address indexed previousPendingAdmin);
    // Initialization (subgraph compatibility: replaces DiamondInitialized)
    event contractInitialized(uint256 timestamp, address indexed owner);
    // Land lifecycle
    event InitialParcelCreated(
        uint256 indexed tokenId,
        address indexed owner,
        uint64 x1,
        uint64 y1,
        uint64 x2,
        uint64 y2,
        uint64 area
    );
    event ParcelCreated(
        uint256 indexed parcelId,
        address indexed owner,
        uint256 x1,
        uint256 y1,
        uint256 x2,
        uint256 y2
    );
    event ParcelSubdivided(uint256 indexed parentTokenId, address indexed owner, uint256[4] childTokenIds);
    event ParcelsMerged(uint256[4] mergedParcelIds, address indexed owner, uint256 indexed newParcelId);
    // Listings / Sales
    event ParcelListed(uint256 indexed parcelId, address indexed seller, uint256 price, bool isPublic, uint256 expiresAt);
    event ListingCancelled(uint256 indexed parcelId, address indexed seller);
    event ParcelSold(uint256 indexed parcelId, address indexed seller, address indexed buyer, uint256 price);
    // Offers
    event OfferMade(
        uint256 indexed parcelId,
        address indexed from,
        address to,
        uint256 offerAmount,
        uint256 expiryBlock,
        uint256 creationFee,
        uint256 offerFee,
        address feeRecipient
    );
    event OfferCancelled(uint256 indexed parcelId, address indexed from);
    event OfferAccepted(uint256 indexed parcelId, address indexed seller, address buyer, uint256 price);
    // Rentals
    event RentalProposalMade(
        uint256 indexed proposalId,
        uint256 indexed parcelId,
        address indexed proposer,
        address owner,
        uint256 rentalAmount,
        uint256 duration,
        uint256 proposalExpiry,
        uint256 outbidAmount,
        address outbidder,
        uint256 previousProposalId
    );
    event RentalAccepted(uint256 indexed proposalId, uint256 indexed parcelId, address indexed owner, address tenant, uint256 rentalAmount, uint256 rentalExpiry);
    event RentalProposalCancelled(uint256 indexed proposalId, uint256 indexed parcelId, address indexed cancelledBy, uint256 refundAmount);
    event RentalEnded(uint256 indexed parcelId, address indexed owner, address indexed tenant, address endedBy);
    // Metadata
    event MetadataUpdated(uint256 indexed tokenId, string url, string mediaUrl, string name, string description);
    // Subgraph-compat: content is the primary media URL (imageURL).
    event ParcelContentUpdated(uint256 indexed parcelId, address indexed owner, string content, bytes32 contentHash);
    // Extra convenience for UIs: separate text updates (not required by subgraph).
    event ParcelTextUpdated(uint256 indexed parcelId, address indexed owner, string name, string description);
    // Admin/config/misc
    event CreditsWithdrawn(address indexed to, uint256 amount);
    event FeesUpdated(
        uint16 saleFeeBps,
        uint16 rentFeeBps,
        uint256 subdivideFeeNative,
        uint256 mergeFeeNative,
        uint256 offerCreationFeeNative,
        uint256 mediaUpdateFeeNative,
        uint256 minFeeNative,
        uint256 listingFeeNative,
        uint256 rentalProposalFeeNative
    );
    event FeeRecipientUpdated(address indexed oldRecipient, address indexed newRecipient);
    event MinFeeUpdated(uint256 newMinFee);
    event Paused(bool isPaused);
    event DurationsUpdated(uint64 maxListDuration, uint64 maxRentDays);
    event ForcedFundsReceived(address indexed from, uint256 amount);
    // New: configurable offer creation fee
    event OfferCreationFeeUpdated(uint256 newFee);
    // Admin-controlled credit transfers
    event CreditsSweep(address indexed from, address indexed to, uint256 amount);

    // ========= Legacy media-update workflow and parity events =========
    // Emitted when a user requests a media/metadata update for a parcel.
    event MediaUpdateRequested(
        uint256 indexed tokenId,
        address indexed requester,
        string proposedImageURL,
        string proposedSiteURL,
        uint256 feePaid
    );
    // Emitted when the mediaUpdateAdmin approves and applies an update.
    event MediaUpdateApproved(uint256 indexed tokenId, string imageURL, string siteURL);
    // Emitted when the mediaUpdateAdmin rejects an update, or when it is canceled/expired.
    event MediaUpdateRejected(uint256 indexed tokenId, string reason);
    // Emitted when a parcel's media URLs are actually changed (legacy parity for subgraph).
    event ParcelMediaUpdated(uint256 indexed tokenId, string imageURL, string siteURL);
    // Admin/config events to mirror legacy surface area.
    event MediaUpdateAdminSet(address indexed newAdmin);
    event MediaUpdateProcessingFeeSet(uint256 newFee);

    // ========= Implementation constructor =========
    /// @dev Locks the logic contract so only the proxy can run the initializer.
    constructor() {
        _initVersion = type(uint8).max;
    }

    // ========= Initializer =========
    /**
     * @notice One-time initializer for the proxy-backed deployment.
     * @param initialAdmin Business admin address (distinct from ProxyAdmin owner).
     * @param playerOne    Recipient of the genesis parcel.
     * @param _feeRecipient EOA that accumulates protocol fees via credits.
     */
    function initialize(
        address initialAdmin,
        address playerOne,
        address _feeRecipient
    ) external initializer {
        if (initialAdmin == address(0) || playerOne == address(0) || _feeRecipient == address(0)) revert ZeroAddress();
        if (!_isEOA(_feeRecipient)) revert RecipientMustBeEOA();

        admin = initialAdmin;
        feeRecipient = _feeRecipient;

        // mirror legacy defaults that were previously inline initializers
        mediaUpdateFeeNative = 0.5e18; // 0.5 POL
        saleFeeBps = 200;              // 2%
        rentFeeBps = 200;              // 2%
        minFeeNative = 0.2e18;         // 0.2 POL
        listingFeeNative = 1.0e18;     // 1 POL
        rentalProposalFeeNative = 1.0e18; // 1 POL
        maxListDuration = 90 days;
        maxRentDays = 365;
        paused = false;

        _mint(playerOne, GENESIS_TOKEN_ID);
        parcels[GENESIS_TOKEN_ID] = ParcelData({
            x1: 0, y1: 0, x2: uint32(MAX_COORD), y2: uint32(MAX_COORD),
            rentalExpiry: 0, lastUpdated: uint64(block.timestamp), tenant: address(0),
            state: uint8(State.ACTIVE_AVAILABLE), listExpiry: 0, listPrice: 0,
            url: "",
            mediaUrl: "",
            name: "Genesis Parcel",
            description: "The original 8192x8192 parcel.",
            contentHash: bytes32(0)
        });

        nextTokenId = GENESIS_TOKEN_ID + 1;

        uint64 area = uint64(MAX_COORD) * uint64(MAX_COORD);
        emit InitialParcelCreated(
            GENESIS_TOKEN_ID,
            playerOne,
            uint64(0),
            uint64(0),
            uint64(MAX_COORD),
            uint64(MAX_COORD),
            area
        );
        emit ParcelCreated(
            GENESIS_TOKEN_ID,
            playerOne,
            0,
            0,
            MAX_COORD,
            MAX_COORD
        );

        emit contractInitialized(block.timestamp, admin);
    }

    function initializeV2(uint256 flag, address collector) external reinitializer(2) onlyAdmin {
        if (collector == address(0)) revert ZeroAddress();
        v2FeatureFlag = flag;
        v2Collector = collector;
    }

    // ========= Example future initializer pattern =========
    // function initializeV2(/* new params */) external reinitializer(2)onlyAdmin {
    //     // set newly added state variables here
    // }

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

    function tokenURI(uint256 tokenId) external view returns (string memory) {
        if (_ownerOf[tokenId] == address(0)) revert NotMinted();
        return parcels[tokenId].url;
    }

    /// @notice Returns the semantic contract version string for off-chain tooling.
    function version() external pure returns (string memory) {
        return "IPB_v2";
    }

    // Compatibility helper for tests expecting a function rather than a constant.
    function minParcelSize() external pure returns (uint32) {
        return MIN_PARCEL_SIZE;
    }

    function maxPossibleParcels() external pure returns (uint256) {
        return MAX_NUM_PARCELS;
    }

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

    /**
     * @notice Returns the content integrity hash for the parcel's current metadata.
     * @dev Front-ends can compute keccak256(abi.encode(url, mediaUrl, name, description))
     *      and compare to this value for tamper detection.
     */
    function getContentHash(uint256 tokenId) external view returns (bytes32) {
        if (_ownerOf[tokenId] == address(0)) revert NotMinted();
        return parcels[tokenId].contentHash;
    }

    // ========= Single entrypoint for all state-changing actions =========
    function exec(uint8 op, bytes calldata data) external payable nonReentrant notPaused(op) onlyEOA returns (bytes memory) {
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
            (
                uint256 tokenId,
                string memory url_,
                string memory media_,
                string memory name_,
                string memory desc_,
                bytes32 contentHash_
            ) = abi.decode(data, (uint256, string, string, string, string, bytes32));
            _requestMediaUpdate(tokenId, url_, media_, name_, desc_, contentHash_);
        } else if (op == 15) { _withdrawCredits(abi.decode(data, (uint256)));
        } else if (op == 21) { (uint256 a, uint256 b, uint256 c, uint256 d) = abi.decode(data, (uint256, uint256, uint256, uint256)); _mergeParcels(a,b,c,d);
        } else { revert InvalidParam(); }
        return "";
    }

    // ========= Admin: fee recipient =========
    function setFeeRecipient(address newRecipient) external onlyAdmin {
        if (newRecipient == address(0)) revert ZeroAddress();
        if (!_isEOA(newRecipient)) revert RecipientMustBeEOA();
        address old = feeRecipient;
        if (newRecipient == old) return;
        // migrate any existing credits to avoid trapping funds due to onlyEOA gating
        uint256 bal = credits[old];
        feeRecipient = newRecipient;
        if (bal > 0) {
            credits[old] = 0;
            credits[newRecipient] += bal;
        }
        emit FeeRecipientUpdated(old, newRecipient);
    }

    function setFees(
        uint16 _saleFeeBps,
        uint16 _rentFeeBps,
        uint256 _subdivideFeeNative,
        uint256 _mergeFeeNative,
        uint256 _offerCreationFeeNative,
        uint256 _mediaUpdateFeeNative,
        uint256 _minFeeNative,
        uint256 _listingFeeNative,
        uint256 _rentalProposalFeeNative
    ) external onlyAdmin {
        saleFeeBps = _saleFeeBps;
        rentFeeBps = _rentFeeBps;
        subdivideFeeNative = _subdivideFeeNative;
        mergeFeeNative = _mergeFeeNative;
        offerCreationFeeNative = _offerCreationFeeNative;
        mediaUpdateFeeNative = _mediaUpdateFeeNative;
        minFeeNative = _minFeeNative;
        listingFeeNative = _listingFeeNative;
        rentalProposalFeeNative = _rentalProposalFeeNative;
        emit FeesUpdated(
            _saleFeeBps,
            _rentFeeBps,
            _subdivideFeeNative,
            _mergeFeeNative,
            _offerCreationFeeNative,
            _mediaUpdateFeeNative,
            _minFeeNative,
            _listingFeeNative,
            _rentalProposalFeeNative
        );
    }

    /**
     * @notice Sets the non-refundable offer creation fee (in native token).
     */
    function setOfferCreationFee(uint256 newFee) external onlyAdmin {
        offerCreationFeeNative = newFee;
        emit OfferCreationFeeUpdated(newFee);
    }

    // ========= Admin: media update configuration =========
    /**
     * @notice Sets the single media update admin EOA. Rotate if the admin is compromised.
     */
    function setMediaUpdateAdmin(address newAdmin) external onlyAdmin {
        if (newAdmin == address(0)) revert ZeroAddress();
        mediaUpdateAdmin = newAdmin;
        emit MediaUpdateAdminSet(newAdmin);
    }

    /**
     * @notice Sets the processing fee for media update requests. Default 0.5 POL.
     */
    function setMediaUpdateFee(uint256 newFee) external onlyAdmin {
        mediaUpdateFeeNative = newFee;
        emit MediaUpdateProcessingFeeSet(newFee);
    }

    function setMinFee(uint256 _minFeeNative) external onlyAdmin {
        minFeeNative = _minFeeNative;
        emit MinFeeUpdated(_minFeeNative);
    }

    function setDurations(uint64 _maxListDuration, uint64 _maxRentDays) external onlyAdmin {
        maxListDuration = _maxListDuration;
        maxRentDays = _maxRentDays;
        emit DurationsUpdated(_maxListDuration, _maxRentDays);
    }

    function setPaused(bool _paused) external onlyAdmin {
        paused = _paused;
        emit Paused(_paused);
    }

    /**
     * @notice Allows admin to transfer credits from one address to another.
     * @dev This enables moving credits to contract addresses (like Gnosis Safe) since
     * feeRecipient is restricted to EOAs. Only admin can call this for security.
     * @param from Address to transfer credits from
     * @param to Address to transfer credits to
     * @param amount Amount of credits to transfer
     */
    function sweepCredits(address from, address to, uint256 amount) external onlyAdmin {
        if (from == address(0) || to == address(0)) revert ZeroAddress();
        if (amount == 0) revert InvalidParam();

        uint256 fromBalance = credits[from];
        if (fromBalance < amount) revert InvalidParam();

        credits[from] = fromBalance - amount;
        credits[to] += amount;

        emit CreditsSweep(from, to, amount);
    }

    /**
     * @notice Transfers admin privileges of the contract to a new account.
     * @dev Can only be called by the current admin. This is a critical function
     * used for the initial setup to hand over control to a multi-sig wallet.
     * @param newAdmin The address of the new admin.
     */
    function transferAdmin(address newAdmin) external onlyAdmin {
        if (newAdmin == address(0)) revert ZeroAddress();
        if (newAdmin == admin) revert InvalidParam();
        pendingAdmin = newAdmin;
        emit AdminTransferInitiated(admin, newAdmin);
    }

    function acceptAdmin() external {
        address expected = pendingAdmin;
        if (msg.sender != expected) revert Unauthorized();
        pendingAdmin = address(0);
        emit AdminTransferred(admin, expected);
        admin = expected;
    }

    function cancelAdminTransfer() external onlyAdmin {
        address previousPending = pendingAdmin;
        if (previousPending == address(0)) revert InvalidState();
        pendingAdmin = address(0);
        emit AdminTransferCancelled(previousPending);
    }

    function proxyAdmin() public view returns (address adminAddress) {
        assembly {
            adminAddress := sload(_ADMIN_SLOT)
        }
    }

    function proxyImplementation() public view returns (address implementationAddress) {
        assembly {
            implementationAddress := sload(_IMPLEMENTATION_SLOT)
        }
    }

    function initializedVersion() external view returns (uint8) {
        return _initVersion;
    }

    // ========= Subdivision: single atomic function with CEI pattern =========

    function _subdivideParcel(uint256 tokenId) internal withLock(tokenId, 1) {
        // Automatically clean up any stale, expired listing state
        // before proceeding with checks. This prevents unnecessary reverts and
        // saves the user from sending a separate cancel transaction.
        _clearIfExpiredListing(tokenId);

        // ================= CHECKS =================
        // Perform all validation upfront
        (address o, uint32 x1, uint32 y1, uint32 x2, uint32 y2, uint32 w) = _precheckSubdivide(tokenId);
        if (o != msg.sender) revert NotOwner();

        // Take payment before state changes
        uint256 fee = subdivideFeeNative;
        if (fee > 0) {
            _takeNative(fee);
        }

        // ================= EFFECTS =================
        // Update all state atomically before external calls

        // Clear any lingering bids (expired AND active) before burning the token.
        _refundAndClearAllBids(tokenId);

        // Credit the fee recipient directly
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
        emit ParcelCreated(firstNewId, o, x1, y1, midX, midY);
        _mint(o, firstNewId + 1); parcels[firstNewId + 1] = _newParcel(midX, y1,   x2,   midY);
        emit ParcelCreated(firstNewId + 1, o, midX, y1, x2, midY);
        _mint(o, firstNewId + 2); parcels[firstNewId + 2] = _newParcel(x1,   midY, midX, y2);
        emit ParcelCreated(firstNewId + 2, o, x1, midY, midX, y2);
        _mint(o, firstNewId + 3); parcels[firstNewId + 3] = _newParcel(midX, midY, x2,   y2);
        emit ParcelCreated(firstNewId + 3, o, midX, midY, x2, y2);
        
        // Emit the event after state changes
        uint256[4] memory childIds = [firstNewId, firstNewId + 1, firstNewId + 2, firstNewId + 3];
        emit ParcelSubdivided(tokenId, o, childIds);

        // ================= INTERACTIONS =================
        // External POL transfer already taken via _takeNative above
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

        // Take payment before state changes
        uint256 fee = mergeFeeNative;
        if (fee > 0) {
            _takeNative(fee);
        }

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
        emit ParcelCreated(parentId, o, minX, minY, minX + (w << 1), minY + (w << 1));

        // Credit fee to recipient (no pending state needed)
        if (fee > 0) {
            credits[feeRecipient] += fee;
        }

        // Emit event after state changes
        uint256[4] memory mergedIds = [a, b, c, d];
        emit ParcelsMerged(mergedIds, o, parentId);

        // ================= INTERACTIONS =================
        // External POL transfer already taken via _takeNative above
    }

    // ========= Marketplace =========
    function _list(uint256 tokenId, uint120 price, uint64 duration, uint256 deadline) internal withLock(tokenId, 3) {
        if (block.timestamp > deadline) revert TransactionExpired();
        if (duration == 0 || duration > maxListDuration) revert InvalidParam();

        if (price == 0 || price > MAX_PRICE_NATIVE) revert PriceTooHigh();
        address o = ownerOf(tokenId);
        if (o != msg.sender) revert NotOwner();
        ParcelData storage p = parcels[tokenId];
        if (p.state != uint8(State.ACTIVE_AVAILABLE)) revert InvalidState();

        uint256 fee = listingFeeNative;
        _takeNative(fee);

        if (fee > 0) {
            credits[feeRecipient] += fee;
        }
        
        uint64 expiry = uint64(block.timestamp) + duration;
        p.state = uint8(State.ACTIVE_LISTED);
        p.listPrice = price;
        p.listExpiry = expiry;
        p.lastUpdated = uint64(block.timestamp);
        emit ParcelListed(tokenId, o, price, true, expiry);
    }

    function _cancelListing(uint256 tokenId) internal {
        _ensureNoValue();
        ParcelData storage p = parcels[tokenId];
        address o = ownerOf(tokenId);
        bool expired = p.listExpiry != 0 && p.listExpiry <= block.timestamp;
        if (msg.sender != o && !expired) revert Unauthorized();
        if (p.state != uint8(State.ACTIVE_LISTED)) revert NotListed();
        p.state = uint8(State.ACTIVE_AVAILABLE);
        p.listPrice = 0;
        p.listExpiry = 0;
        p.lastUpdated = uint64(block.timestamp);
        emit ListingCancelled(tokenId, o);
    }

    function _buyListed(uint256 tokenId, uint120 maxPrice, uint256 deadline) internal withLock(tokenId, 5) {
        if (block.timestamp > deadline) revert TransactionExpired();
            _clearIfExpiredListing(tokenId); // <— added this for consistency so it works just like in rentals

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

        // Take payment before state changes
        _takeNative(price);

        uint256 toSeller = price - fee;
        credits[seller] += toSeller;
        if (fee > 0) credits[feeRecipient] += fee;

        p.state = uint8(State.ACTIVE_AVAILABLE);
        p.listPrice = 0;
        p.listExpiry = 0;
        p.lastUpdated = uint64(block.timestamp);

        _transfer(seller, buyer, tokenId);
        emit ParcelSold(tokenId, seller, buyer, price);
    }


function _makeOffer(uint256 tokenId, uint128 amount, uint64 expiry, uint256 deadline) internal withLock(tokenId, 6) {
        if (block.timestamp > deadline) revert TransactionExpired();
        if (ownerOf(tokenId) == msg.sender) revert Unauthorized();

        _clearIfExpiredListing(tokenId);
        if (amount == 0 || amount > MAX_PRICE_NATIVE) revert PriceTooHigh();
        if (expiry <= block.timestamp + 60) revert InvalidParam();
        ParcelData storage p = parcels[tokenId];
        if (p.state != uint8(State.ACTIVE_AVAILABLE)) revert InvalidState();
        
        Offer storage cur = offers[tokenId];
        if (cur.buyer != address(0)) {
            if (cur.expiry > block.timestamp) {
                uint256 minNext = (uint256(cur.amount) * 105) / 100;
                if (amount < minNext) revert OfferTooLow();
            }
            // remove previous offer from escrow totals before overwriting
            totalOffersEscrowed -= uint256(cur.amount);
            _releaseEscrowToCredits(cur.buyer, cur.amount);
        }
        // Collect escrow + non-refundable creation fee in a single payment.
        uint256 totalIn = uint256(amount) + offerCreationFeeNative;
        if (msg.value != totalIn) revert InvalidValue();
        if (offerCreationFeeNative > 0) {
            credits[feeRecipient] += offerCreationFeeNative;
        }

        offers[tokenId] = Offer({ buyer: msg.sender, amount: amount, expiry: expiry });
        // add new offer to escrow totals
        totalOffersEscrowed += uint256(amount);

        address toAddr = ownerOf(tokenId);
        emit OfferMade(
            tokenId,
            msg.sender,
            toAddr,
            amount,
            expiry,
            offerCreationFeeNative,
            0,
            feeRecipient
        );
    }

    function _cancelOffer(uint256 tokenId) internal {
        _ensureNoValue();
        ParcelData storage p = parcels[tokenId];
        if (p.state != uint8(State.ACTIVE_AVAILABLE) && p.state != uint8(State.ACTIVE_LISTED)) revert InvalidState();

        Offer storage cur = offers[tokenId];
        address b = cur.buyer;
        if (b == address(0)) revert NoActiveOffer();
        // Disallow maker self-cancel before expiry; only owner can cancel pre-expiry.
        if (cur.expiry > block.timestamp) {
            address o = ownerOf(tokenId);
            if (msg.sender != o) revert Unauthorized();
        }
        uint128 amt = cur.amount;
        // remove from escrow totals
        totalOffersEscrowed -= uint256(amt);
        delete offers[tokenId];
        _releaseEscrowToCredits(b, amt);
        emit OfferCancelled(tokenId, b);
    }

    function _acceptOffer(uint256 tokenId, uint256 deadline) internal withLock(tokenId, 8) {
        _ensureNoValue();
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
        // remove from escrow totals
        totalOffersEscrowed -= amount;
        delete offers[tokenId];
        _refundAndClearRentProposal(tokenId);

        _transfer(seller, buyer, tokenId);
        parcels[tokenId].lastUpdated = uint64(block.timestamp);
        
        emit OfferAccepted(tokenId, seller, buyer, amount);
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
        if (total == 0) revert InvalidParam();
        if (total > MAX_PRICE_NATIVE) revert PriceTooHigh();
        
        RentProposal storage rp = rentProposals[tokenId];

        // Prepare outbid context if a proposal exists
        uint256 outbidAmount = 0;
        address outbidder = address(0);
        uint256 previousProposalId = currentProposalIdByParcel[tokenId];
        // Check for a pre-existing proposal
        if (rp.proposer != address(0)) {
            // If it's still ACTIVE, enforce the outbidding rule
            if (rp.expiry > block.timestamp) {
                uint256 minNext = (uint256(rp.totalAmount) * 105) / 100;
                if (total < minNext) revert RentTooLow();
            }
            // Capture outbid context then refund the previous proposer (active or expired)
            outbidAmount = uint256(rp.totalAmount);
            outbidder = rp.proposer;
            totalRentEscrowed -= uint256(rp.totalAmount);
            _releaseEscrowToCredits(rp.proposer, rp.totalAmount);
        }
        uint256 totalIn = total + rentalProposalFeeNative;
        _takeNative(totalIn);
        if (rentalProposalFeeNative > 0) {
            credits[feeRecipient] += rentalProposalFeeNative;
        }
        rentProposals[tokenId] = RentProposal({
            proposer: msg.sender, totalAmount: uint128(total),
            dailyRate: dailyRate, daysCount: daysCount, expiry: expiry
        });
        totalRentEscrowed += uint256(total);
        uint256 proposalId = ++nextProposalId;
        currentProposalIdByParcel[tokenId] = proposalId;
        emit RentalProposalMade(
            proposalId,
            tokenId,
            msg.sender,
            ownerOf(tokenId),
            total,
            daysCount,
            expiry,
            outbidAmount,
            outbidder,
            previousProposalId
        );
    }

    // ========= Offer ID helpers (subgraph/front-end compatibility) =========
    // Subgraph-only offerId wrappers removed to reduce bytecode size.

    function _cancelRentProposal(uint256 tokenId) internal {
        _ensureNoValue();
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
        totalRentEscrowed -= uint256(amt);
        uint256 proposalId = currentProposalIdByParcel[tokenId];
        delete rentProposals[tokenId];
        currentProposalIdByParcel[tokenId] = 0;
        _releaseEscrowToCredits(pr, amt);
        emit RentalProposalCancelled(proposalId, tokenId, msg.sender, amt);
    }

    function _acceptRentProposal(uint256 tokenId, uint256 deadline) internal withLock(tokenId, 11) {
        _ensureNoValue();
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

        // ADD THIS BLOCK
        uint256 finalExpiry = block.timestamp + (uint256(rp.daysCount) * 1 days);
        if (finalExpiry > type(uint64).max) {
            revert InvalidParam();
        }
        // END ADDITION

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
        totalRentEscrowed -= total;
        uint256 proposalId = currentProposalIdByParcel[tokenId];
        delete rentProposals[tokenId];
        currentProposalIdByParcel[tokenId] = 0;

        emit RentalAccepted(proposalId, tokenId, o, tenant, total, p.rentalExpiry);
    }

    function _endRental(uint256 tokenId) internal {
        _ensureNoValue();
        ParcelData storage p = parcels[tokenId];
        if (p.state != uint8(State.ACTIVE_RENTED)) revert InvalidState();

        bool isExpired = p.rentalExpiry <= block.timestamp;

        if (isExpired) {
            // If the rental HAS expired, anyone can call this to clean up the state.
        } else {
            // If the rental has NOT expired, ONLY the tenant can end it early.
            if (msg.sender != p.tenant) revert Unauthorized();
        }
        address o = ownerOf(tokenId);
        address t = p.tenant;
        p.state = uint8(State.ACTIVE_AVAILABLE);
        p.tenant = address(0);
        p.rentalExpiry = 0;
        p.lastUpdated = uint64(block.timestamp);
        emit RentalEnded(tokenId, o, t, msg.sender);
    }

    // ========= Media / Metadata =========
    /**
     * @notice Internal helper to apply metadata fields atomically to a parcel.
     * @dev Does not emit events. Callers emit legacy parity events after applying.
     */
    function _applyMetadata(
        uint256 tokenId,
        string memory url_,
        string memory media_,
        string memory name_,
        string memory desc_,
        bytes32 contentHash_
    ) internal {
        ParcelData storage p = parcels[tokenId];
        p.url = url_;
        p.mediaUrl = media_;
        p.name = name_;
        p.description = desc_;
        p.contentHash = contentHash_;
        p.lastUpdated = uint64(block.timestamp);
    }

    /**
     * @notice Submit a media/metadata update request. Locks the parcel until resolved.
     * @dev Requires exact fee payment; fee is retained regardless of outcome.
     *      Request expires after 5 minutes and can be explicitly expired.
     *      Uses a persistent asset lock (no user lock) to block conflicting ops.
     */
    function _requestMediaUpdate(
        uint256 tokenId,
        string memory url_,
        string memory media_,
        string memory name_,
        string memory desc_,
        bytes32 contentHash_
    ) internal {
        if (bytes(url_).length > 256) revert InvalidParam();
        if (bytes(media_).length > 256) revert InvalidParam();
        if (bytes(name_).length > 128) revert InvalidParam();
        if (bytes(desc_).length > 512) revert InvalidParam();
        if (contentHash_ == bytes32(0)) revert MediaUpdateZeroHash();

        // Fee must be paid exactly on submission.
        if (msg.value != mediaUpdateFeeNative) {
            revert IncorrectMediaUpdateFee(mediaUpdateFeeNative, msg.value);
        }

        address o = ownerOf(tokenId);
        ParcelData storage p = parcels[tokenId];

        // Access: tenant controls while rented, otherwise owner.
        if (p.state == uint8(State.ACTIVE_RENTED)) {
            if (msg.sender != p.tenant) revert Unauthorized();
        } else {
            if (msg.sender != o) revert NotOwner();
        }

        // Handle existing request first: if expired, clear it (and its lock) and emit rejection.
        MediaUpdateRequest storage req = mediaRequests[tokenId];
        if (req.requester != address(0)) {
            if (block.timestamp > req.expiry) {
                // Clear expired request and its lock, then continue to accept the new one.
                if (assetLocks[tokenId].holder == req.requester) {
                    delete assetLocks[tokenId];
                }
                delete mediaRequests[tokenId];
                emit MediaUpdateRejected(tokenId, "Expired without approval");
            } else {
                revert MediaUpdateAlreadyPending();
            }
        }

        // Refuse to proceed if another operation currently locks the asset.
        if (assetLocks[tokenId].holder != address(0)) revert AssetLocked();

        // Persist request with a 5-minute validity window.
        uint64 expiry = uint64(block.timestamp + 5 minutes);
        mediaRequests[tokenId] = MediaUpdateRequest({
            requester: msg.sender,
            expiry: expiry,
            imageURL: media_,
            siteURL: url_,
            name: name_,
            description: desc_,
            contentHash: contentHash_
        });

        // Persistently lock the asset (no user-level op lock) until resolution.
        assetLocks[tokenId] = AssetLock({ holder: msg.sender, expiry: expiry, op: 13 });

        // Credit the fee to the feeRecipient via pull-payments.
        credits[feeRecipient] += msg.value;

        emit MediaUpdateRequested(tokenId, msg.sender, media_, url_, msg.value);
    }

    // ========= Media admin workflow =========
    /**
     * @notice Approves a pending media update and applies it to the parcel.
     * @dev Only the configured mediaUpdateAdmin (EOA) can approve. Reverts if expired.
     */
    function approveMediaUpdate(uint256 tokenId) external nonReentrant onlyEOA {
        if (msg.sender != mediaUpdateAdmin) revert MustHaveMediaUpdateAdminRole(msg.sender);
        MediaUpdateRequest storage req = mediaRequests[tokenId];
        address requester = req.requester;
        if (requester == address(0)) revert MediaUpdateRequestNotPending();
        if (block.timestamp > req.expiry) revert MediaUpdateExpired();

        // Cache for events before clearing storage
        string memory imageURL = req.imageURL;
        string memory siteURL = req.siteURL;
        string memory name_ = req.name;
        string memory description_ = req.description;
        bytes32 contentHash_ = req.contentHash;
        _applyMetadata(tokenId, siteURL, imageURL, name_, description_, contentHash_);

        // Clear request and persistent lock
        delete mediaRequests[tokenId];
        if (assetLocks[tokenId].holder == requester) {
            delete assetLocks[tokenId];
        }

        emit MediaUpdateApproved(tokenId, imageURL, siteURL);
        emit ParcelMediaUpdated(tokenId, imageURL, siteURL);
        emit ParcelContentUpdated(tokenId, ownerOf(tokenId), imageURL, contentHash_);
        emit ParcelTextUpdated(tokenId, ownerOf(tokenId), name_, description_);
    }

    /**
     * @notice Rejects a pending media update request with a reason.
     * @dev Only mediaUpdateAdmin (EOA). Works whether expired or not.
     */
    function rejectMediaUpdate(uint256 tokenId, string calldata reason) external nonReentrant onlyEOA {
        if (msg.sender != mediaUpdateAdmin) revert MustHaveMediaUpdateAdminRole(msg.sender);
        MediaUpdateRequest storage req = mediaRequests[tokenId];
        address requester = req.requester;
        if (requester == address(0)) revert MediaUpdateRequestNotPending();
        delete mediaRequests[tokenId];
        if (assetLocks[tokenId].holder == requester) {
            delete assetLocks[tokenId];
        }
        emit MediaUpdateRejected(tokenId, bytes(reason).length == 0 ? "Rejected by admin" : reason);
    }

    /**
     * @notice Allows the current parcel controller (owner or active tenant) to cancel a pending media update.
     */
    function cancelMediaUpdateRequest(uint256 tokenId) external nonReentrant onlyEOA {
        MediaUpdateRequest storage req = mediaRequests[tokenId];
        address requester = req.requester;
        if (requester == address(0)) revert MediaUpdateRequestNotPending();

        ParcelData storage p = parcels[tokenId];
        bool isOwner = (ownerOf(tokenId) == msg.sender);
        bool isTenant = (p.state == uint8(State.ACTIVE_RENTED) && p.tenant == msg.sender);
        if (!isOwner && !isTenant) revert Unauthorized();

        delete mediaRequests[tokenId];
        if (assetLocks[tokenId].holder == requester) {
            delete assetLocks[tokenId];
        }
        emit MediaUpdateRejected(tokenId, "Canceled by user");
    }

    /**
     * @notice Expires a stale (5+ minutes old) media update request and releases the lock.
     */
    function expireMediaUpdate(uint256 tokenId) external nonReentrant onlyEOA {
        MediaUpdateRequest storage req = mediaRequests[tokenId];
        address requester = req.requester;
        if (requester == address(0)) revert MediaUpdateRequestNotPending();
        if (block.timestamp <= req.expiry) revert MediaUpdateNotExpired();
        delete mediaRequests[tokenId];
        if (assetLocks[tokenId].holder == requester) {
            delete assetLocks[tokenId];
        }
        emit MediaUpdateRejected(tokenId, "Expired without approval");
    }



    function _withdrawCredits(uint256 amount) internal {
        _ensureNoValue();
        uint256 bal = credits[msg.sender];
        if (amount == 0) amount = bal;
        if (amount == 0 || amount > bal) revert InvalidParam();
        
        credits[msg.sender] = bal - amount;
        emit CreditsWithdrawn(msg.sender, amount);

        bool success = _pushNative(msg.sender, amount);

        if (!success) {
            revert NativeTransferFail();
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
            description: "",
            contentHash: bytes32(0)
        });
    }

    function _refundAndClearOffer(uint256 tokenId) internal {
        Offer storage o = offers[tokenId];
        if (o.buyer != address(0)) {
            uint128 amount = o.amount; address buyer = o.buyer;
            totalOffersEscrowed -= uint256(amount);
            delete offers[tokenId];
            _releaseEscrowToCredits(buyer, amount);
        }
    }

    function _refundAndClearRentProposal(uint256 tokenId) internal {
        RentProposal storage rp = rentProposals[tokenId];
        if (rp.proposer != address(0)) {
            uint128 totalAmount = rp.totalAmount; address proposer = rp.proposer;
            totalRentEscrowed -= uint256(totalAmount);
            delete rentProposals[tokenId];
            currentProposalIdByParcel[tokenId] = 0;
            _releaseEscrowToCredits(proposer, totalAmount);
        }
    }

    function _refundAndClearAllBids(uint256 tokenId) internal {
        _refundAndClearOffer(tokenId);
        _refundAndClearRentProposal(tokenId);
    }



    function _calculateFinalFee(uint256 amount, uint16 bps) internal view returns (uint256) {
        uint256 calculatedFee = (amount * bps) / 10_000;
        uint256 fee = calculatedFee > minFeeNative ? calculatedFee : minFeeNative;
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
            emit ListingCancelled(tokenId, ownerOf(tokenId));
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
        totalBurned += 1;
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
        _validateSquarePow2Min(w, y2 - y1, MIN_PARCEL_SIZE * 2);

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
            _validateSquarePow2Min(wi, p.y2 - p.y1, MIN_PARCEL_SIZE);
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

    // ========= Native POL Helper Functions =========
    function _ensureNoValue() internal view {
        if (msg.value != 0) revert InvalidValue();
    }

    function _takeNative(uint256 amount) internal {
        if (msg.value != amount) revert InvalidValue();
    }

    function _pushNative(address to, uint256 amount) internal returns (bool) {
        if (amount == 0) return true;
        (bool ok,) = to.call{value: amount}("");
        return ok;
    }

    // Accept forced sends of POL
    receive() external payable {
        if (msg.value > 0) {
            credits[feeRecipient] += msg.value; // Auto-allocate to feeRecipient
            emit ForcedFundsReceived(msg.sender, msg.value);
        }
    }

    // ========= View Helpers for Invariant Testing =========
    function totalEscrowed() external view returns (uint256 offersSum, uint256 rentSum) {
        return (totalOffersEscrowed, totalRentEscrowed);
    }

    // ========= Testing Helpers =========
    /**
     * @notice Helper function for testing to set credits directly
     * @dev Only for testing purposes
     */
    function setCredits(address account, uint256 amount) external onlyAdmin {
        credits[account] = amount;
    }

    // ========= ERC165 Interface Detection for Explorer Compatibility =========
    bytes4 private constant INTERFACE_ID_ERC165 = 0x01ffc9a7;
    bytes4 private constant INTERFACE_ID_ERC721 = 0x80ac58cd;
    bytes4 private constant INTERFACE_ID_ERC721_METADATA = 0x5b5e139f;

    function supportsInterface(bytes4 interfaceId) external pure returns (bool) {
        return interfaceId == INTERFACE_ID_ERC165 ||
               interfaceId == INTERFACE_ID_ERC721 ||
               interfaceId == INTERFACE_ID_ERC721_METADATA;
    }

    // ========= Supply and Metrics for Explorer Display =========
    function totalSupply() external view returns (uint256) {
        return nextTokenId - GENESIS_TOKEN_ID - totalBurned;
    }

    // ========= Utils =========
    function _isEOA(address a) internal view returns (bool) {
        return a.code.length == 0;
    }

    function _requireInitAuthority() internal view {
        address sender = msg.sender;
        if (sender != admin && sender != proxyAdmin()) revert Unauthorized();
    }

    // ========= Reserved storage for future upgrades =========
    address public pendingAdmin;
    uint256 public v2FeatureFlag;
    address public v2Collector;
    uint256[47] private __gap;
}
