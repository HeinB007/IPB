// SPDX-License-Identifier: MIT
pragma solidity 0.8.28;

/// @title ERC-7201 namespaced storage for Example app (V1)
/// @notice Uses a deterministic storage slot to isolate module state
library ExampleStorage {
    // keccak256(abi.encode(uint256(keccak256("example.app.storage")) - 1)) & ~bytes32(uint256(0xff)) pattern
    // Using the common ERC-7201 convention
    bytes32 internal constant STORAGE_LOCATION = 0x1c1c2b7e2b184a8fb135eaaa3b4aa49e2d1e7f0132706a8045f1a6d51e146a00;

    struct State {
        // initialization and control
        uint64 initializedVersion; // 0 = uninitialized, 1 = v1 initialized, 2 = v2 reinitialized, ...
        bool paused;
        address admin;
        address guardian; // pause-only role

        // app data
        uint256 value; // demo value
        mapping(address => uint256) balances; // demo accounting
    }

    function state() internal pure returns (State storage s) {
        bytes32 slot = STORAGE_LOCATION;
        assembly {
            s.slot := slot
        }
    }
}

