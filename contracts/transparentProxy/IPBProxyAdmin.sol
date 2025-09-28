// SPDX-License-Identifier: MIT
pragma solidity 0.8.28;

import {IIPBTransparentUpgradeableProxy} from "./IPBTransparentUpgradeableProxy.sol";
import {Ownable} from "@openzeppelin/contracts/access/Ownable.sol";

/**
 * @dev Administrative controller for {IPBTransparentUpgradeableProxy}. The account that owns this contract holds the
 * exclusive authority to trigger upgrades on the proxy while all other callers interact with the implementation logic
 * through the proxy transparently. Ownership should be assigned to a robust governance address (e.g. multisig or
 * timelock).
 */
contract IPBProxyAdmin is Ownable {
    /// @dev Signals the admin API version to external tooling. Matches OZ's 5.x interface expectations.
    string public constant UPGRADE_INTERFACE_VERSION = "5.0.0";

    constructor(address initialOwner) Ownable(initialOwner) {}

    /**
     * @dev Upgrades the proxy to `implementation` and optionally executes a call on the new implementation with `data`.
     * For pure implementation swaps, pass an empty byte string for `data`.
     */
    function upgradeAndCall(
        IIPBTransparentUpgradeableProxy proxy,
        address implementation,
        bytes memory data
    ) public payable virtual onlyOwner {
        proxy.upgradeToAndCall{value: msg.value}(implementation, data);
    }
}
