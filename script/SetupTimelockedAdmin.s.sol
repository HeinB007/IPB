// SPDX-License-Identifier: MIT
pragma solidity 0.8.28;

import "forge-std/Script.sol";
import "forge-std/console.sol";

import {TransparentUpgradeableProxy} from "../contracts/transparentProxy/TransparentProxy.sol";
import {ProxyAdmin} from "../contracts/transparentProxy/ProxyAdmin.sol";
import {TimelockedProxyAdmin} from "../contracts/transparentProxy/TimelockedProxyAdmin.sol";

/// @title SetupTimelockedAdmin
/// @notice Deploys a TimelockedProxyAdmin owned by a Gnosis Safe and transfers proxy admin to it
/// Env:
/// - PROXY: address of the proxy to protect
/// - SAFE: Gnosis Safe address (becomes owner of the timelocked admin)
/// - DELAY: seconds for the timelock delay (e.g., 172800 for 48h)
/// - PRIVATE_KEY: key of current ProxyAdmin owner to authorize changeProxyAdmin
contract SetupTimelockedAdmin is Script {
    bytes32 private constant ADMIN_SLOT = 0xb53127684a568b3173ae13b9f8a6016e243e63b6e8ee1178d6a717850b5d6103;

    function run() external {
        address proxy = vm.envAddress("PROXY");
        address safe = vm.envAddress("SAFE");
        uint48 delay = uint48(vm.envUint("DELAY"));

        uint256 pk = vm.envUint("PRIVATE_KEY");
        address sender = vm.addr(pk);

        console.log("Proxy:", proxy);
        console.log("Gnosis Safe (owner of timelock):", safe);
        console.log("Delay (s):", delay);
        console.log("Sender (must own current ProxyAdmin):", sender);

        vm.startBroadcast(pk);

        // 1) Deploy timelocked admin owned by the Safe
        TimelockedProxyAdmin tla = new TimelockedProxyAdmin(safe, delay);
        console.log("TimelockedProxyAdmin deployed:", address(tla));

        // 2) Find current proxy admin from EIP-1967 slot and change to new timelocked admin
        address adminAddr = _readAdmin(proxy);
        console.log("Current proxy admin:", adminAddr);

        ProxyAdmin currentAdmin = ProxyAdmin(adminAddr);
        currentAdmin.changeProxyAdmin(TransparentUpgradeableProxy(payable(proxy)), address(tla));
        console.log("Proxy admin changed to timelocked admin");

        vm.stopBroadcast();

        // Summary
        console.log("Done. Use TimelockedProxyAdmin to propose/execute upgrades:");
        console.log("  proposeUpgrade(%s, <impl>, <data>, <codehash>, <constHash>, <minVersion>)", proxy);
        console.log("  ... wait delay ...");
        console.log("  executeUpgrade(%s)", proxy);
    }

    function _readAdmin(address proxy) internal view returns (address admin) {
        bytes32 word = vm.load(proxy, ADMIN_SLOT);
        admin = address(uint160(uint256(word)));
    }
}

