// SPDX-License-Identifier: UNLICENSED
pragma solidity ^0.8.13;

import {Script, console} from "forge-std/Script.sol";
import {Counter} from "../src/Counter.sol";
import {TimelockController} from "lib/openzeppelin-contracts/contracts/governance/TimelockController.sol";

contract CounterScript is Script {
    Counter public counter;
    TimelockController public timelock;

    function setUp() public {}

    function run() public {
        vm.startBroadcast();

        // Deploy TimelockController
        address[] memory proposers = new address[](1);
        proposers[0] = msg.sender;
        address[] memory executors = new address[](1);
        executors[0] = msg.sender;
        timelock = new TimelockController(86400, proposers, executors, msg.sender); // 1 day delay, deployer as admin

        // Deploy Counter with initial owner as deployer
        counter = new Counter(msg.sender);

        // Transfer ownership to TimelockController
        counter.transferOwnership(address(timelock));

        vm.stopBroadcast();
    }
}
