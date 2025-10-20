// SPDX-License-Identifier: MIT
pragma solidity 0.8.28;

import "forge-std/Script.sol";
import "forge-std/console2.sol";

import {IPB} from "../contracts/IPB_Heavy/IPBMaxV1.sol";
import {IPBMaxTransparentUpgradeableProxy} from "../contracts/IPB_Heavy/IPBMaxTransparentUpgradeableProxy.sol";
import {IPBMaxProxyAdmin} from "../contracts/IPB_Heavy/IPBMaxProxyAdmin.sol";
import {TimelockController} from "../contracts/IPB_Heavy/IPBTimelockController.sol";

/// @notice Deploys the IPBMax transparent upgradeable proxy pointing at an existing implementation.
/// @dev Expects the implementation contract (V1) and governance timelock to already exist on-chain.
contract DeployIPBMaxProxyMainnet is Script {
    function run() external returns (address proxy, address proxyAdmin) {
        address deployer = vm.envOr("DEPLOYER", msg.sender);
        address logic = vm.envAddress("LOGIC");
        address timelock = vm.envAddress("TIMELOCK");
        address businessAdmin = vm.envAddress("BUSINESS_ADMIN");
        address playerOne = vm.envAddress("PLAYER_ONE");
        address feeRecipient = vm.envAddress("FEE_RECIPIENT");

        _validateInputs(logic, timelock, businessAdmin, playerOne, feeRecipient);

        bytes memory initData = abi.encodeCall(IPB.initialize, (businessAdmin, playerOne, feeRecipient));

        console2.log("=== Deploy IPBMax Transparent Proxy ===");
        console2.log("Deployer:", deployer);
        console2.log("Implementation (logic):", logic);
        console2.log("Timelock (ProxyAdmin owner):", timelock);
        console2.log("Business admin:", businessAdmin);
        console2.log("Player One:", playerOne);
        console2.log("Fee recipient:", feeRecipient);
        console2.log("Initializer calldata:");
        console2.logBytes(initData);
        console2.log("=======================================");

        vm.startBroadcast(deployer);
        IPBMaxTransparentUpgradeableProxy proxied = new IPBMaxTransparentUpgradeableProxy(
            logic,
            timelock,
            initData
        );
        vm.stopBroadcast();

        proxy = address(proxied);
        proxyAdmin = proxied.proxyAdmin();

        console2.log("Proxy deployed at:", proxy);
        console2.log("Proxy admin (fresh):", proxyAdmin);
        console2.log("Proxy admin owner():", IPBMaxProxyAdmin(proxyAdmin).owner());
        console2.log("Proxy currentImplementation():", proxied.currentImplementation());

        // Snapshot timelock configuration for runbook records
        TimelockController tl = TimelockController(payable(timelock));
        console2.log("Timelock getMinDelay():", tl.getMinDelay());

        IPB ipbProxy = IPB(payable(proxy));
        console2.log("Proxy reports admin():", ipbProxy.admin());
        console2.log("Proxy reports feeRecipient():", ipbProxy.feeRecipient());
        console2.log("Proxy reports ownerOf(1):", ipbProxy.ownerOf(1));
        console2.log("Proxy reports version():", ipbProxy.version());

        return (proxy, proxyAdmin);
    }

    function _validateInputs(
        address logic,
        address timelock,
        address businessAdmin,
        address playerOne,
        address feeRecipient
    ) internal view {
        if (logic == address(0)) revert("LOGIC not set");
        if (timelock == address(0)) revert("TIMELOCK not set");
        if (businessAdmin == address(0)) revert("BUSINESS_ADMIN not set");
        if (playerOne == address(0)) revert("PLAYER_ONE not set");
        if (feeRecipient == address(0)) revert("FEE_RECIPIENT not set");
        if (logic.code.length == 0) revert("LOGIC has no runtime code");
        if (feeRecipient.code.length != 0) revert("FEE_RECIPIENT must be an EOA");
    }
}
