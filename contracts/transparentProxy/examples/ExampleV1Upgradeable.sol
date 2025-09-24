// SPDX-License-Identifier: MIT
pragma solidity 0.8.28;

import {ExampleStorage} from "./ExampleStorage.sol";

/// @title ExampleV1Upgradeable
/// @notice Upgradeable logic using ERC-7201 namespaced storage, no storage gaps
/// - Initializer protects against re-initialization
/// - Guardian can pause; Admin required to unpause (separation of duties)
/// - Withdraw is never paused to preserve user exits
contract ExampleV1Upgradeable {
    using ExampleStorage for ExampleStorage.State;

    // --- Events
    event Paused(address indexed guardian);
    event Unpaused(address indexed admin);
    event ValueSet(uint256 value);
    event Deposit(address indexed user, uint256 amount);
    event Withdraw(address indexed user, uint256 amount);
    event AdminTransferStarted(address indexed previousAdmin, address indexed newAdmin);
    event AdminTransferred(address indexed previousAdmin, address indexed newAdmin);
    event GuardianUpdated(address indexed previousGuardian, address indexed newGuardian);

    // --- Constructor: lock the implementation
    constructor() {
        // Lock the implementation to prevent initialization on the logic contract
        ExampleStorage.State storage s = ExampleStorage.state();
        s.initializedVersion = type(uint64).max;
    }

    // --- Modifiers
    modifier onlyAdmin() {
        ExampleStorage.State storage s = ExampleStorage.state();
        require(msg.sender == s.admin, "Not admin");
        _;
    }

    modifier onlyGuardian() {
        ExampleStorage.State storage s = ExampleStorage.state();
        require(msg.sender == s.guardian, "Not guardian");
        _;
    }

    modifier whenNotPaused() {
        require(!ExampleStorage.state().paused, "Paused");
        _;
    }

    // --- Initializer
    function initialize(address admin_, address guardian_) external {
        ExampleStorage.State storage s = ExampleStorage.state();
        require(s.initializedVersion == 0, "Already initialized");
        require(admin_ != address(0) && guardian_ != address(0), "Zero addr");
        s.initializedVersion = 1;
        s.admin = admin_;
        s.guardian = guardian_;
        s.paused = false;
        s.value = 100; // default
    }

    // --- Accessors
    function version() external pure virtual returns (uint256) { return 1; }
    function constantHash() external pure virtual returns (bytes32) {
        // Invariant constants identifier; keep same across compatible upgrades
        return keccak256("EXAMPLE_CONSTANTS_V1");
    }
    function admin() external view returns (address) { return ExampleStorage.state().admin; }
    function guardian() external view returns (address) { return ExampleStorage.state().guardian; }
    function paused() external view returns (bool) { return ExampleStorage.state().paused; }
    function value() external view returns (uint256) { return ExampleStorage.state().value; }
    function balanceOf(address user) external view returns (uint256) { return ExampleStorage.state().balances[user]; }

    // --- Controls
    function pause() external onlyGuardian {
        ExampleStorage.State storage s = ExampleStorage.state();
        s.paused = true;
        emit Paused(msg.sender);
    }

    function unpause() external onlyAdmin {
        ExampleStorage.State storage s = ExampleStorage.state();
        s.paused = false;
        emit Unpaused(msg.sender);
    }

    // --- Admin management (Ownable2Step-like)
    function transferAdmin(address newAdmin) external onlyAdmin {
        require(newAdmin != address(0), "Zero addr");
        ExampleStorage.State storage s = ExampleStorage.state();
        // misuse `balances` mapping key 0x0 could be unsafe; define explicit pendingAdmin
        // Add pendingAdmin into namespaced storage by using a slot via assembly packed into the same namespace:
        // For simplicity and transparency, we store pendingAdmin in admin variable temporarily not allowed; use a dedicated internal slot.
        _setPendingAdmin(newAdmin);
        emit AdminTransferStarted(s.admin, newAdmin);
    }

    function acceptAdmin() external {
        ExampleStorage.State storage s = ExampleStorage.state();
        address p = _getPendingAdmin();
        require(msg.sender == p, "Not pending");
        address prev = s.admin;
        s.admin = p;
        _setPendingAdmin(address(0));
        emit AdminTransferred(prev, s.admin);
    }

    function setGuardian(address newGuardian) external onlyAdmin {
        require(newGuardian != address(0), "Zero addr");
        ExampleStorage.State storage s = ExampleStorage.state();
        address prev = s.guardian;
        s.guardian = newGuardian;
        emit GuardianUpdated(prev, newGuardian);
    }

    // --- Demo app logic
    function setValue(uint256 newValue) external onlyAdmin whenNotPaused {
        ExampleStorage.State storage s = ExampleStorage.state();
        s.value = newValue;
        emit ValueSet(newValue);
    }

    function deposit(uint256 amount) external whenNotPaused {
        ExampleStorage.State storage s = ExampleStorage.state();
        s.balances[msg.sender] += amount;
        emit Deposit(msg.sender, amount);
    }

    // Never blocked: emergency guardians must not block exits
    function withdraw(uint256 amount) external {
        ExampleStorage.State storage s = ExampleStorage.state();
        uint256 bal = s.balances[msg.sender];
        require(bal >= amount, "insufficient");
        s.balances[msg.sender] = bal - amount;
        emit Withdraw(msg.sender, amount);
    }

    // --- Internal helpers for pending admin using the same ERC-7201 namespace
    // We allocate a derived slot for pendingAdmin inside the namespace by hashing the namespace with a sub-key.
    bytes32 private constant _PENDING_ADMIN_SUBKEY = keccak256("example.app.storage.pendingAdmin");

    function _pendingAdminSlot() private pure returns (bytes32 slot) {
        // Derive a sub-slot from the main namespace to avoid collisions while staying in the same logical module
        bytes32 ns = ExampleStorage.STORAGE_LOCATION;
        slot = keccak256(abi.encodePacked(ns, _PENDING_ADMIN_SUBKEY));
    }

    function _getPendingAdmin() private view returns (address a) {
        bytes32 slot = _pendingAdminSlot();
        assembly { a := sload(slot) }
    }

    function _setPendingAdmin(address a) private {
        bytes32 slot = _pendingAdminSlot();
        assembly { sstore(slot, a) }
    }
}
