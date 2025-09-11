// SPDX-License-Identifier: MIT
pragma solidity ^0.8.27;

import {Ownable} from "@openzeppelin/contracts/access/Ownable.sol";
import {ERC1967Utils} from "@openzeppelin/contracts/proxy/ERC1967/ERC1967Utils.sol";
import {StorageSlot} from "@openzeppelin/contracts/utils/StorageSlot.sol";

/**
 * @title MyProjectProxyAdmin
 * @dev Admin contract for managing MyProject transparent proxies
 * @notice This contract handles upgrades and admin changes for proxy contracts
 *         following the four-layer admin control hierarchy from the plan
 * @custom:security-contact security@yourprotocol.com
 */
contract MyProjectProxyAdmin is Ownable {
    /**
     * @dev Constructor that sets the initial owner
     * @param initialOwner Address of the initial owner (should be TimelockController)
     */
    constructor(address initialOwner) Ownable(initialOwner) {}

    /**
     * @dev Upgrades a proxy to a new implementation
     * @param proxy Address of the proxy to upgrade
     * @param implementation Address of the new implementation
     * @notice Only callable by the owner (TimelockController)
     */
    function upgrade(
        address payable proxy,
        address implementation
    ) public virtual onlyOwner {
        // For simple upgrade without calling any function
        upgradeAndCall(proxy, implementation, "");
    }

    /**
     * @dev Upgrades a proxy to a new implementation and calls a function
     * @param proxy Address of the proxy to upgrade
     * @param implementation Address of the new implementation
     * @param data Encoded function call to execute after upgrade
     * @notice Only callable by the owner (TimelockController)
     */
    function upgradeAndCall(
        address payable proxy,
        address implementation,
        bytes memory data
    ) public payable virtual onlyOwner {
        // Call the upgrade function on the proxy
        (bool success,) = proxy.call{value: msg.value}(
            abi.encodeWithSignature("upgradeToAndCall(address,bytes)", implementation, data)
        );
        require(success, "Upgrade failed");
    }

    /**
     * @dev Changes the admin of a proxy
     * @param proxy Address of the proxy
     * @param newAdmin Address of the new admin
     * @notice Only callable by the owner (TimelockController)
     */
    function changeProxyAdmin(
        address payable proxy,
        address newAdmin
    ) public virtual onlyOwner {
        // Call the proxy's changeAdmin function
        (bool success,) = proxy.call(
            abi.encodeWithSignature("changeAdmin(address)", newAdmin)
        );
        require(success, "Change admin failed");
    }
}