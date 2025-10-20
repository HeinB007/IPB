// SPDX-License-Identifier: MIT
pragma solidity 0.8.28;

import {Ownable} from "@openzeppelin/contracts/access/Ownable.sol";
import {IIPBMaxTransparentUpgradeableProxy} from "./IPBMaxTransparentUpgradeableProxy.sol";

/**
 * @title IPBMaxProxyAdmin
 * @notice Minimal admin controller for the IPBMax Transparent proxy. The contract owner is the
 *         only entity allowed to trigger upgrades; all other governance controls should be handled
 *         externally (e.g. multisig or timelock) that ultimately owns this admin.
 */
contract IPBMaxProxyAdmin is Ownable {
    /// @dev Matches the interface version exposed by OpenZeppelin's ProxyAdmin (v5.x series).
    string public constant UPGRADE_INTERFACE_VERSION = "5.0.0";

    event Upgraded(address indexed proxy, address indexed implementation, bytes data);

    constructor(address initialOwner) Ownable(initialOwner) {}

    /**
     * @notice Upgrade the proxy to a new implementation and optionally perform a call in the same
     *         transaction (typically an initializer for the new logic contract).
     * @param proxy            Target proxy that should be upgraded.
     * @param implementation   New implementation logic contract.
     * @param data             Optional calldata executed on the implementation after the upgrade.
     */
    function upgradeAndCall(
        IIPBMaxTransparentUpgradeableProxy proxy,
        address implementation,
        bytes calldata data
    ) external payable onlyOwner {
        if (implementation.code.length == 0) revert("NoCode");
        proxy.upgradeToAndCall{value: msg.value}(implementation, data);
        emit Upgraded(address(proxy), implementation, data);
    }
}
