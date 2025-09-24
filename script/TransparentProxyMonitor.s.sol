// SPDX-License-Identifier: MIT
pragma solidity 0.8.28;

import "forge-std/Script.sol";
import "forge-std/console.sol";

contract TransparentProxyMonitor is Script {
    function run() external view {
        address proxy = vm.envAddress("PROXY");

        // EIP-1967 slots
        bytes32 IMPL_SLOT = 0x360894a13ba1a3210667c828492db98dca3e2076cc3735a920a3ca505d382bbc;
        bytes32 ADMIN_SLOT = 0xb53127684a568b3173ae13b9f8a6016e243e63b6e8ee1178d6a717850b5d6103;

        address impl = address(uint160(uint256(vm.load(proxy, IMPL_SLOT))));
        address admin = address(uint160(uint256(vm.load(proxy, ADMIN_SLOT))));

        console.log("Proxy:", proxy);
        console.log("Implementation:", impl);
        console.log("ProxyAdmin:", admin);
    }
}

