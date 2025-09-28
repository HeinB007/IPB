// SPDX-License-Identifier: MIT
pragma solidity 0.8.28;

import {ERC1967Proxy} from "@openzeppelin/contracts/proxy/ERC1967/ERC1967Proxy.sol";
import {ERC1967Utils} from "@openzeppelin/contracts/proxy/ERC1967/ERC1967Utils.sol";
import {IERC1967} from "@openzeppelin/contracts/interfaces/IERC1967.sol";
import {IPBMaxProxyAdmin} from "./IPBMaxProxyAdmin.sol";

/**
 * @dev ABI surface for the IPBMax transparent proxy. The proxy does not expose this interface in
 *      its own ABI, so management tooling interacts with it through this type to avoid selector
 *      clashes with the implementation.
 */
interface IIPBMaxTransparentUpgradeableProxy is IERC1967 {
    function upgradeToAndCall(address newImplementation, bytes calldata data) external payable;
}

/**
 * @title IPBMaxTransparentUpgradeableProxy
 * @notice Thin wrapper around OpenZeppelin's TransparentUpgradeableProxy tailored for the IPBMax
 *         deployment. Deploys an `IPBMaxProxyAdmin` owned by `initialOwner` and delegates all
 *         non-admin calls to the implementation. The admin account can only execute upgrade
 *         operations, never application logic.
 */
contract IPBMaxTransparentUpgradeableProxy is ERC1967Proxy {
    address private immutable _admin;

    error ProxyDeniedAdminAccess();

    constructor(address _logic, address initialOwner, bytes memory _data) payable ERC1967Proxy(_logic, _data) {
        _admin = address(new IPBMaxProxyAdmin(initialOwner));
        ERC1967Utils.changeAdmin(_proxyAdmin());
    }

    function _proxyAdmin() internal view virtual returns (address) {
        return _admin;
    }

    function _fallback() internal virtual override {
        if (msg.sender == _proxyAdmin()) {
            if (msg.sig != IIPBMaxTransparentUpgradeableProxy.upgradeToAndCall.selector) {
                revert ProxyDeniedAdminAccess();
            }
            _dispatchUpgradeToAndCall();
        } else {
            super._fallback();
        }
    }

    function _dispatchUpgradeToAndCall() private {
        (address newImplementation, bytes memory data) = abi.decode(msg.data[4:], (address, bytes));
        ERC1967Utils.upgradeToAndCall(newImplementation, data);
    }
}
