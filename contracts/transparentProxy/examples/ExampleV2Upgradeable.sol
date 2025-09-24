// SPDX-License-Identifier: MIT
pragma solidity 0.8.28;

import {ExampleV1Upgradeable} from "./ExampleV1Upgradeable.sol";

/// @dev V2 defines an extended storage view using the SAME ERC-7201 namespace
library ExampleStorageV2 {
    // Same location as V1: 0x1c1c2b7e2b184a8fb135eaaa3b4aa49e2d1e7f0132706a8045f1a6d51e146a00
    bytes32 internal constant STORAGE_LOCATION = 0x1c1c2b7e2b184a8fb135eaaa3b4aa49e2d1e7f0132706a8045f1a6d51e146a00;

    struct State {
        uint64 initializedVersion;
        bool paused;
        address admin;
        address guardian;
        uint256 value;
        mapping(address => uint256) balances;
        // New fields must be appended only
        uint256 newFeature; // appended in V2
    }

    function state() internal pure returns (State storage s) {
        bytes32 slot = STORAGE_LOCATION;
        assembly { s.slot := slot }
    }
}

/// @title ExampleV2Upgradeable
/// @notice Extends V1 by appending storage and adding new logic; preserves existing layout
contract ExampleV2Upgradeable is ExampleV1Upgradeable {
    using ExampleStorageV2 for ExampleStorageV2.State;

    event NewFeatureSet(uint256 value);

    // Reinitializer pattern (version 2)
    function initializeV2(uint256 defaultNewFeature) external {
        ExampleStorageV2.State storage s = ExampleStorageV2.state();
        require(s.initializedVersion < 2, "V2 already init");
        s.initializedVersion = 2;
        s.newFeature = defaultNewFeature;
    }

    function version() external pure override returns (uint256) { return 2; }

    function constantHash() external pure override returns (bytes32) {
        // Keep identical to V1 for invariants; change only when intentionally breaking compat
        return keccak256("EXAMPLE_CONSTANTS_V1");
    }

    function setNewFeature(uint256 v) external {
        ExampleStorageV2.State storage s = ExampleStorageV2.state();
        // Allow setting even when paused; this is a governance parameter example
        require(msg.sender == s.admin, "Not admin");
        s.newFeature = v;
        emit NewFeatureSet(v);
    }

    function newFeature() external view returns (uint256) {
        return ExampleStorageV2.state().newFeature;
    }
}
