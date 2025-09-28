// SPDX-License-Identifier: MIT
pragma solidity 0.8.28;

import {ERC1967Utils} from "@openzeppelin/contracts/proxy/ERC1967/ERC1967Utils.sol";
import {ERC1967Proxy} from "@openzeppelin/contracts/proxy/ERC1967/ERC1967Proxy.sol";
import {IERC1967} from "@openzeppelin/contracts/interfaces/IERC1967.sol";
import {IPBProxyAdmin} from "./IPBProxyAdmin.sol";

/**
 * @dev Interface used to interact with {IPBTransparentUpgradeableProxy}. All proxy admin operations are surfaced
 * through this ABI so the implementation cannot accidentally hijack the management interface via selector clashes.
 */
interface IIPBTransparentUpgradeableProxy is IERC1967 {
    /// @dev Mirrors {UUPSUpgradeable-upgradeToAndCall} to perform implementation upgrades with optional call data.
    function upgradeToAndCall(address newImplementation, bytes calldata data) external payable;
}

/**
 * @dev Transparent upgradeable proxy wired to an {IPBProxyAdmin}. This is a thin wrapper around the canonical
 * OpenZeppelin implementation that locks the admin to an immutable ProxyAdmin instance and forwards all operational
 * calls to the implementation when invoked by any account other than the admin. The admin account is strictly reserved
 * for upgrade operations and cannot reach the implementation logic through the proxy.
 *
 * The constructor deploys a dedicated {IPBProxyAdmin} owned by `initialOwner`. Upgrades must be triggered through that
 * admin contract which can later transfer ownership if required. See OpenZeppelin's transparent proxy pattern docs for
 * operational guidance.
 */
contract IPBTransparentUpgradeableProxy is ERC1967Proxy {
    // Immutable admin instance prevents redundant SLOADs and ensures upgrades are mediated via the admin contract.
    address private immutable _admin;

    /// @dev Thrown when the current admin attempts to fallback to the implementation logic.
    error ProxyDeniedAdminAccess();

    /**
     * @dev Deploys an upgradeable proxy pointing at `_logic`. An {IPBProxyAdmin} owned by `initialOwner` is created
     * and registered as the proxy admin. Optional initialization data can be supplied via `_data`.
     */
    constructor(address _logic, address initialOwner, bytes memory _data) payable ERC1967Proxy(_logic, _data) {
        _admin = address(new IPBProxyAdmin(initialOwner));
        // Persist the admin address in the dedicated ERC-1967 storage slot for compatibility tooling.
        ERC1967Utils.changeAdmin(_proxyAdmin());
    }

    /**
     * @dev Exposes the admin address for internal checks.
     */
    function _proxyAdmin() internal view virtual returns (address) {
        return _admin;
    }

    /**
     * @dev Routes calls depending on the caller. Admin-only calls must target `upgradeToAndCall`, all other callers
     * execute the implementation logic transparently.
     */
    function _fallback() internal virtual override {
        if (msg.sender == _proxyAdmin()) {
            if (msg.sig != IIPBTransparentUpgradeableProxy.upgradeToAndCall.selector) {
                revert ProxyDeniedAdminAccess();
            }
            _dispatchUpgradeToAndCall();
        } else {
            super._fallback();
        }
    }

    /**
     * @dev Performs the actual upgrade + optional call sequence using the ERC-1967 helper utilities.
     */
    function _dispatchUpgradeToAndCall() private {
        (address newImplementation, bytes memory data) = abi.decode(msg.data[4:], (address, bytes));
        ERC1967Utils.upgradeToAndCall(newImplementation, data);
    }
}
