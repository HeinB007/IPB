// SPDX-License-Identifier: MIT
pragma solidity 0.8.28;

import "forge-std/Script.sol";
import "forge-std/console2.sol";

import {TimelockController} from "../contracts/IPB_Heavy/IPBTimelockController.sol";

/**
 * @notice Forge script for deploying the IPB timelock controller to Polygon PoS mainnet.
 *
 * To broadcast with a Trezor hardware wallet run (example):
 * forge script IPB/TimelockControllerDeployMainnet/DeployTimelockController.s.sol \
 *   --rpc-url $POLYGON_RPC_URL \
 *   --sender 0x3dD07fbDfF955b2706F41866577fA5e3F9974871 \
 *   --trezor \
 *   --broadcast
 */
contract DeployTimelockControllerScript is Script {
    address internal constant SAFE = 0xe5C01cF203Ec2880b50fe68ACD11C44682f32844;
    uint256 internal constant MIN_DELAY_SECONDS = 120; // 2 minutes
    bool internal constant OPEN_EXECUTION = false;

    function run() external {
        address[] memory proposers = _singleAddressArray(SAFE);
        address[] memory executors = OPEN_EXECUTION ? _singleAddressArray(address(0)) : _singleAddressArray(SAFE);

        vm.startBroadcast();
        TimelockController timelock = new TimelockController({
            minDelay: MIN_DELAY_SECONDS,
            proposers: proposers,
            executors: executors,
            admin: address(0)
        });
        vm.stopBroadcast();

        console2.log("TimelockController deployed at", address(timelock));
        console2.log("Min delay seconds", MIN_DELAY_SECONDS);
        console2.log("Proposer[0]", proposers[0]);
        console2.log("Executor[0]", executors[0]);
    }

    function _singleAddressArray(address value) private pure returns (address[] memory array) {
        array = new address[](1);
        array[0] = value;
    }
}
