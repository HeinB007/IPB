// SPDX-License-Identifier: MIT
pragma solidity 0.8.28;

import "forge-std/Script.sol";
import "forge-std/console.sol";

/// @title ProxyUpgradeCompatibilityScript
/// @notice Pre-check script to validate upgrade compatibility before executing an upgrade
/// - Verifies code presence and (optional) codehash
/// - Verifies constants via constantHash() (optional expected)
/// - Verifies version monotonicity via version()
/// - Optional forked dry-run to simulate upgrade and sanity-check invariants
contract ProxyUpgradeCompatibilityScript is Script {
    // EIP-1967 implementation slot
    bytes32 private constant IMPL_SLOT = 0x360894a13ba1a3210667c828492db98dca3e2076cc3735a920a3ca505d382bbc;

    function run() external {
        address proxy = vm.envAddress("PROXY");
        address newImpl = vm.envAddress("NEW_IMPL");
        // Optional inputs
        bytes32 expectedCodehash = vm.envOr("EXPECTED_CODEHASH", bytes32(0));
        bytes32 expectedConstHash = vm.envOr("EXPECTED_CONST_HASH", bytes32(0));
        uint256 minNewVersion = vm.envOr("MIN_NEW_VERSION", uint256(0));

        // Optional dry-run settings
        string memory forkUrl = vm.envOr("FORK_URL", string(""));
        uint256 forkBlock = vm.envOr("FORK_BLOCK", uint256(0));
        bool doSimulate = vm.envOr("DO_SIMULATE", false);
        address proxyAdmin = vm.envOr("PROXY_ADMIN", address(0));
        bytes memory upgradeData = vm.envOr("UPGRADE_DATA", bytes(""));

        console.log("[Precheck] Proxy:", proxy);
        console.log("[Precheck] New Impl:", newImpl);

        // Read old implementation from EIP-1967 slot
        address oldImpl = _readImplementation(proxy);
        console.log("[Precheck] Current Impl:", oldImpl);

        // Code presence
        require(newImpl.code.length > 0, "new impl has no code");

        // Codehash match (optional)
        bytes32 actualCodehash = _codehash(newImpl);
        console.logBytes32(actualCodehash);
        if (expectedCodehash != bytes32(0)) {
            require(actualCodehash == expectedCodehash, "codehash mismatch");
        }

        // Constant hash checks (optional or relative)
        bytes32 newConstHash = _tryConstHash(newImpl);
        if (expectedConstHash != bytes32(0)) {
            require(newConstHash == expectedConstHash, "constant hash mismatch");
        } else {
            bytes32 oldConstHash = _tryConstHash(proxy); // calls via proxy -> old impl
            if (oldConstHash != bytes32(0) && newConstHash != bytes32(0)) {
                // Default: require equality if both sides expose constantHash
                require(newConstHash == oldConstHash, "constant hash changed");
            }
        }

        // Version monotonicity (if available)
        uint256 oldVersion = _tryVersion(proxy); // via proxy
        uint256 newVersion = _tryVersion(newImpl);
        if (oldVersion > 0 && newVersion > 0) {
            require(newVersion >= oldVersion, "version decreased");
        }
        if (minNewVersion > 0 && newVersion > 0) {
            require(newVersion >= minNewVersion, "version below minimum");
        }

        // Optional forked dry-run simulation
        if (doSimulate) {
            require(bytes(forkUrl).length > 0, "FORK_URL required for simulate");
            uint256 forkId = forkBlock > 0 ? vm.createFork(forkUrl, forkBlock) : vm.createFork(forkUrl);
            vm.selectFork(forkId);

            // Baseline sanity probes if present
            (bool okP, bytes memory pausedBefore) = _staticCall(proxy, "paused()");
            (bool okV, bytes memory valueBefore) = _staticCall(proxy, "value()");

            // Perform upgrade under admin
            require(proxyAdmin != address(0), "PROXY_ADMIN required");
            vm.startPrank(proxyAdmin);
            (bool ok, ) = proxy.call(abi.encodeWithSignature("upgradeToAndCall(address,bytes)", newImpl, upgradeData));
            vm.stopPrank();
            require(ok, "dry-run upgrade failed");

            // Post checks
            (bool okP2, bytes memory pausedAfter) = _staticCall(proxy, "paused()");
            (bool okV2, bytes memory valueAfter) = _staticCall(proxy, "value()");

            // If both probes exist, ensure pause state not unexpectedly changed by upgrade
            if (okP && okP2) {
                require(keccak256(pausedBefore) == keccak256(pausedAfter), "paused changed");
            }
            // If value is a governance param that should persist, compare. If reinitializer intends to change, skip by not exposing value() or accept hash override.
            if (okV && okV2) {
                require(keccak256(valueBefore) == keccak256(valueAfter), "value changed");
            }

            console.log("[Precheck] Dry-run simulation passed");
        }

        console.log("[Precheck] All static checks passed");
    }

    // --- helpers
    function _readImplementation(address proxy) internal view returns (address impl) {
        bytes32 data = vm.load(proxy, IMPL_SLOT);
        impl = address(uint160(uint256(data)));
    }

    function _codehash(address a) internal view returns (bytes32 h) {
        assembly { h := extcodehash(a) }
    }

    function _tryConstHash(address a) internal view returns (bytes32 h) {
        (bool ok, bytes memory out) = a.staticcall(abi.encodeWithSignature("constantHash()"));
        if (ok && out.length == 32) {
            h = abi.decode(out, (bytes32));
        }
    }

    function _tryVersion(address a) internal view returns (uint256 v) {
        (bool ok, bytes memory out) = a.staticcall(abi.encodeWithSignature("version()"));
        if (ok && out.length >= 32) {
            v = abi.decode(out, (uint256));
        }
    }

    function _staticCall(address target, string memory sig) internal view returns (bool ok, bytes memory out) {
        (ok, out) = target.staticcall(abi.encodeWithSignature(sig));
    }
}

