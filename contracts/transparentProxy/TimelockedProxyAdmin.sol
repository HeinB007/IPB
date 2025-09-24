// SPDX-License-Identifier: MIT
pragma solidity 0.8.28;

import {TransparentUpgradeableProxy} from "./TransparentProxy.sol";

/// @title TimelockedProxyAdmin
/// @notice Minimal timelock wrapper for proxy upgrades with constant delay and two-step ownership
contract TimelockedProxyAdmin {
    // --- Ownership (Ownable2Step)
    address private _owner;
    address private _pendingOwner;

    event OwnershipTransferStarted(address indexed previousOwner, address indexed newOwner);
    event OwnershipTransferred(address indexed previousOwner, address indexed newOwner);

    error NotOwner();
    error NotPendingOwner();

    modifier onlyOwner() {
        if (msg.sender != _owner) revert NotOwner();
        _;
    }

    constructor(address initialOwner, uint48 delaySeconds) {
        _owner = initialOwner;
        emit OwnershipTransferred(address(0), initialOwner);
        UPGRADE_DELAY = delaySeconds;
    }

    function owner() external view returns (address) { return _owner; }
    function pendingOwner() external view returns (address) { return _pendingOwner; }
    function transferOwnership(address newOwner) external onlyOwner {
        _pendingOwner = newOwner;
        emit OwnershipTransferStarted(_owner, newOwner);
    }
    function acceptOwnership() external {
        if (msg.sender != _pendingOwner) revert NotPendingOwner();
        address prev = _owner;
        _owner = _pendingOwner;
        _pendingOwner = address(0);
        emit OwnershipTransferred(prev, _owner);
    }

    // --- Timelock config
    uint48 public immutable UPGRADE_DELAY; // e.g., 48 hours in prod

    struct PendingUpgrade {
        address implementation;
        bytes data;
        uint48 eta;
        // Optional pre-checks; zero values disable the corresponding check
        bytes32 expectedCodehash;  // extcodehash(newImpl)
        bytes32 expectedConstHash; // constantHash() return
        uint256 minVersion;        // require version() >= minVersion
    }

    mapping(address => PendingUpgrade) public pending; // proxy => upgrade

    event UpgradeProposed(address indexed proxy, address indexed implementation, uint48 eta);
    event UpgradeExecuted(address indexed proxy, address indexed implementation);
    event UpgradeCancelled(address indexed proxy);

    function proposeUpgrade(
        TransparentUpgradeableProxy proxy,
        address implementation,
        bytes calldata data,
        bytes32 expectedCodehash,
        bytes32 expectedConstHash,
        uint256 minVersion
    ) external onlyOwner {
        uint48 eta = uint48(block.timestamp) + UPGRADE_DELAY;
        pending[address(proxy)] = PendingUpgrade({
            implementation: implementation,
            data: data,
            eta: eta,
            expectedCodehash: expectedCodehash,
            expectedConstHash: expectedConstHash,
            minVersion: minVersion
        });
        emit UpgradeProposed(address(proxy), implementation, eta);
    }

    function cancelUpgrade(TransparentUpgradeableProxy proxy) external onlyOwner {
        delete pending[address(proxy)];
        emit UpgradeCancelled(address(proxy));
    }

    function executeUpgrade(TransparentUpgradeableProxy proxy) external onlyOwner payable {
        PendingUpgrade memory p = pending[address(proxy)];
        require(p.eta != 0 && block.timestamp >= p.eta, "Too early");
        // Pre-check: codehash
        if (p.expectedCodehash != bytes32(0)) {
            require(_codehash(p.implementation) == p.expectedCodehash, "codehash mismatch");
        }
        // Pre-check: constantHash()
        if (p.expectedConstHash != bytes32(0)) {
            (bool okC, bytes memory outC) = p.implementation.staticcall(abi.encodeWithSignature("constantHash()"));
            require(okC && outC.length == 32 && abi.decode(outC, (bytes32)) == p.expectedConstHash, "constant mismatch");
        }
        // Pre-check: version()
        if (p.minVersion > 0) {
            (bool okV, bytes memory outV) = p.implementation.staticcall(abi.encodeWithSignature("version()"));
            require(okV && outV.length >= 32 && abi.decode(outV, (uint256)) >= p.minVersion, "version too low");
        }
        // Perform upgrade via proxy's admin interface
        (bool ok, ) = address(proxy).call{value: msg.value}(abi.encodeWithSignature(
            "upgradeToAndCall(address,bytes)", p.implementation, p.data
        ));
        require(ok, "upgrade failed");
        emit UpgradeExecuted(address(proxy), p.implementation);
        delete pending[address(proxy)];
    }

    function _codehash(address a) internal view returns (bytes32 h) {
        assembly { h := extcodehash(a) }
    }
}
