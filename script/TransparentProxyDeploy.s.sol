// SPDX-License-Identifier: MIT
pragma solidity 0.8.28;

import "forge-std/Script.sol";
import "forge-std/console.sol";

import {TransparentUpgradeableProxy} from "../contracts/transparentProxy/TransparentProxy.sol";
import {ProxyAdmin} from "../contracts/transparentProxy/ProxyAdmin.sol";
import {ExampleV1Upgradeable} from "../contracts/transparentProxy/examples/ExampleV1Upgradeable.sol";

contract TransparentProxyDeploy is Script {
    function run() external returns (address proxy, address admin, address impl) {
        address deployer = vm.envOr("DEPLOYER", msg.sender);
        address guardian = vm.envOr("GUARDIAN", msg.sender);

        vm.startBroadcast();

        // Deploy ProxyAdmin owned by deployer
        ProxyAdmin proxyAdmin = new ProxyAdmin(deployer);
        admin = address(proxyAdmin);

        // Deploy implementation V1
        ExampleV1Upgradeable v1 = new ExampleV1Upgradeable();
        impl = address(v1);

        // Prepare initializer
        bytes memory initData = abi.encodeWithSelector(ExampleV1Upgradeable.initialize.selector, deployer, guardian);

        // Deploy proxy with ProxyAdmin as admin
        TransparentUpgradeableProxy p = new TransparentUpgradeableProxy(impl, admin, initData);
        proxy = address(p);

        vm.stopBroadcast();

        console.log("Proxy:", proxy);
        console.log("ProxyAdmin:", admin);
        console.log("Implementation V1:", impl);

        // Persist deployment info for ops
        string memory deploymentInfo = string(
            abi.encodePacked(
                "PROXY=", vm.toString(proxy), "\n",
                "PROXY_ADMIN=", vm.toString(admin), "\n",
                "IMPLEMENTATION_V1=", vm.toString(impl), "\n"
            )
        );
        vm.writeFile(".env.deployment", deploymentInfo);
    }
}
