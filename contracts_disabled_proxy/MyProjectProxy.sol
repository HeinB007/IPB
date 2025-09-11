// SPDX-License-Identifier: MIT
pragma solidity ^0.8.27;

import {ERC1967Proxy} from "@openzeppelin/contracts/proxy/ERC1967/ERC1967Proxy.sol";
import {ERC1967Utils} from "@openzeppelin/contracts/proxy/ERC1967/ERC1967Utils.sol";

/**
 * @title MyProjectProxy
 * @dev Transparent upgradeable proxy for MyProject implementations
 * @notice This contract delegates all calls to the current implementation
 *         while allowing admin functions to be handled by a separate ProxyAdmin
 * @custom:security-contact security@yourprotocol.com
 */
contract MyProjectProxy is ERC1967Proxy {
    // Immutable admin address to avoid storage reads
    address private immutable _admin;

    /**
     * @dev The proxy caller is the current admin, and can't fallback to the proxy target.
     */
    error ProxyDeniedAdminAccess();

    /**
     * @dev Constructor that sets the initial implementation and admin
     * @param _logic Address of the initial implementation contract
     * @param initialAdmin Address of the initial admin (should be ProxyAdmin)
     * @param _data Initialization data to call on the implementation
     */
    constructor(
        address _logic,
        address initialAdmin,
        bytes memory _data
    ) payable ERC1967Proxy(_logic, _data) {
        _admin = initialAdmin;
        // Set the admin in ERC1967 storage for compatibility
        ERC1967Utils.changeAdmin(initialAdmin);
    }

    /**
     * @dev Returns the admin of this proxy.
     */
    function _proxyAdmin() internal view virtual returns (address) {
        return _admin;
    }

    /**
     * @dev If caller is the admin process the call internally, otherwise transparently fallback to the proxy behavior.
     */
    function _fallback() internal virtual override {
        if (msg.sender == _proxyAdmin()) {
            // For transparent proxy, admin can only call upgrade functions
            bytes4 selector = msg.sig;
            if (selector != 0x3659cfe6) { // upgradeToAndCall(address,bytes)
                revert ProxyDeniedAdminAccess();
            } else {
                _dispatchUpgradeToAndCall();
            }
        } else {
            super._fallback();
        }
    }

    /**
     * @dev Upgrade the implementation of the proxy.
     */
    function _dispatchUpgradeToAndCall() private {
        (address newImplementation, bytes memory data) = abi.decode(msg.data[4:], (address, bytes));
        ERC1967Utils.upgradeToAndCall(newImplementation, data);
    }

    /**
     * @dev Changes the admin of the proxy
     * @param newAdmin Address of the new admin
     * @notice Only callable by the current admin
     */
    function changeAdmin(address newAdmin) external {
        if (msg.sender != _proxyAdmin()) {
            revert ProxyDeniedAdminAccess();
        }
        ERC1967Utils.changeAdmin(newAdmin);
    }
}