// SPDX-License-Identifier: MIT
pragma solidity 0.8.28;

import "forge-std/Script.sol";
import "forge-std/console.sol";

import {TransparentUpgradeableProxy} from "../contracts/transparentProxy/TransparentProxy.sol";
import {ProxyAdmin} from "../contracts/transparentProxy/ProxyAdmin.sol";
import {ExampleV2Upgradeable} from "../contracts/transparentProxy/examples/ExampleV2Upgradeable.sol";

contract TransparentProxyUpgrade is Script {
    function run() external {
        address proxyAddr = vm.envAddress("PROXY");
        address adminAddr = vm.envAddress("PROXY_ADMIN");

        vm.startBroadcast();

        ExampleV2Upgradeable v2 = new ExampleV2Upgradeable();

        // Optional reinitializer data
        bytes memory data = abi.encodeWithSelector(ExampleV2Upgradeable.initializeV2.selector, uint256(42));

        ProxyAdmin(adminAddr).upgradeAndCall(TransparentUpgradeableProxy(payable(proxyAddr)), address(v2), data);

        vm.stopBroadcast();

        console.log("Upgraded proxy:", proxyAddr);
        console.log("New impl:", address(v2));
    }
}

