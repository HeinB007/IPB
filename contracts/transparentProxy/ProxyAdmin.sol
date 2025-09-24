// SPDX-License-Identifier: MIT
pragma solidity 0.8.28;

import {TransparentUpgradeableProxy} from "./TransparentProxy.sol";

/// @title ProxyAdmin (lean, Ownable2Step)
/// @notice Manages one or many TransparentUpgradeableProxy instances
/// - Ownable2Step prevents accidental lockout
/// - Exposes upgrade helpers mirroring OpenZeppelin's ProxyAdmin surface
contract ProxyAdmin {
    address private _owner;
    address private _pendingOwner;

    event OwnershipTransferStarted(address indexed previousOwner, address indexed newOwner);
    event OwnershipTransferred(address indexed previousOwner, address indexed newOwner);

    error NotOwner();
    error NotPendingOwner();

    constructor(address initialOwner) {
        _owner = initialOwner;
        emit OwnershipTransferred(address(0), initialOwner);
    }

    // --- Ownership
    function owner() public view returns (address) {
        return _owner;
    }

    function pendingOwner() public view returns (address) {
        return _pendingOwner;
    }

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

    modifier onlyOwner() {
        if (msg.sender != _owner) revert NotOwner();
        _;
    }

    // --- Upgrade helpers (OZ-compatible names)
    function getProxyImplementation(TransparentUpgradeableProxy proxy) public view returns (address) {
        // admin-only in OZ; read via proxy.admin() style is admin-only too.
        // We rely on the proxy's admin-only getter for exact compatibility.
        (bool ok, bytes memory ret) = address(proxy).staticcall(abi.encodeWithSignature("implementation()"));
        require(ok && ret.length == 32, "impl read failed");
        return abi.decode(ret, (address));
    }

    function getProxyAdmin(TransparentUpgradeableProxy proxy) public view returns (address) {
        (bool ok, bytes memory ret) = address(proxy).staticcall(abi.encodeWithSignature("admin()"));
        require(ok && ret.length == 32, "admin read failed");
        return abi.decode(ret, (address));
    }

    function changeProxyAdmin(TransparentUpgradeableProxy proxy, address newAdmin) external onlyOwner {
        // call proxy.changeAdmin(newAdmin)
        (bool ok, ) = address(proxy).call(abi.encodeWithSignature("changeAdmin(address)", newAdmin));
        require(ok, "changeAdmin failed");
    }

    function upgrade(TransparentUpgradeableProxy proxy, address implementation) external onlyOwner {
        // Use upgradeTo for pure implementation switch without calling into the new logic
        (bool ok, ) = address(proxy).call(abi.encodeWithSignature("upgradeTo(address)", implementation));
        require(ok, "upgrade failed");
    }

    function upgradeAndCall(TransparentUpgradeableProxy proxy, address implementation, bytes calldata data) external payable onlyOwner {
        (bool ok, ) = address(proxy).call{value: msg.value}(abi.encodeWithSignature("upgradeToAndCall(address,bytes)", implementation, data));
        require(ok, "upgradeAndCall failed");
    }
}
