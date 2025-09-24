// SPDX-License-Identifier: MIT
pragma solidity 0.8.28;

import "forge-std/Test.sol";
import "forge-std/StdInvariant.sol";

import {TransparentUpgradeableProxy} from "../../contracts/transparentProxy/TransparentProxy.sol";
import {ProxyAdmin} from "../../contracts/transparentProxy/ProxyAdmin.sol";
import {ExampleV1Upgradeable} from "../../contracts/transparentProxy/examples/ExampleV1Upgradeable.sol";
import {ExampleV2Upgradeable} from "../../contracts/transparentProxy/examples/ExampleV2Upgradeable.sol";

/// Handler performing many actions; invariants read its view of expected state
interface VmCheat {
    function prank(address) external;
}

contract ProxyHandler {
    TransparentUpgradeableProxy public proxy;
    ProxyAdmin public proxyAdmin;
    address public adminEOA;
    address public guardianEOA;

    address[] public actors;
    mapping(address => uint256) public expectedBalance;

    bool public upgraded;
    bool public adminFallbackSuccess; // should remain false
    uint256 public lastSeenVersion;   // monotonic

    // Foundry cheatcodes binding (hevm address)
    address constant HEVM_ADDRESS = address(uint160(uint256(keccak256('hevm cheat code'))));
    VmCheat constant vm = VmCheat(HEVM_ADDRESS);

    constructor(
        TransparentUpgradeableProxy _proxy,
        ProxyAdmin _proxyAdmin,
        address _adminEOA,
        address _guardianEOA,
        address[] memory _actors
    ) {
        proxy = _proxy;
        proxyAdmin = _proxyAdmin;
        adminEOA = _adminEOA;
        guardianEOA = _guardianEOA;
        actors = _actors;

        // initialize lastSeenVersion
        lastSeenVersion = _version();
    }

    // --- Action helpers
    function _paused() internal view returns (bool p) {
        (bool ok, bytes memory out) = address(proxy).staticcall(abi.encodeWithSignature("paused()"));
        if (ok && out.length >= 32) p = abi.decode(out, (bool));
    }

    function _version() internal view returns (uint256 v) {
        (bool ok, bytes memory out) = address(proxy).staticcall(abi.encodeWithSignature("version()"));
        if (ok && out.length >= 32) v = abi.decode(out, (uint256));
    }

    function _balanceOf(address a) internal view returns (uint256 b) {
        (bool ok, bytes memory out) = address(proxy).staticcall(abi.encodeWithSignature("balanceOf(address)", a));
        if (ok && out.length >= 32) b = abi.decode(out, (uint256));
    }

    function _actor(uint256 seed) internal view returns (address) {
        if (actors.length == 0) return address(0);
        return actors[seed % actors.length];
    }

    // --- Actions (called by invariant engine)
    function actDeposit(uint256 whoSeed, uint256 amount) external {
        address who = _actor(whoSeed);
        if (who == address(0)) return;
        amount = _bound(amount, 1, 1e24);
        if (_paused()) return; // do nothing when paused; invariants assert pause behavior
        // Execute deposit via proxy as who
        vm.prank(who);
        (bool ok, ) = address(proxy).call(abi.encodeWithSignature("deposit(uint256)", amount));
        if (ok) {
            expectedBalance[who] += amount;
        }
    }

    function actWithdraw(uint256 whoSeed, uint256 amount) external {
        address who = _actor(whoSeed);
        if (who == address(0)) return;
        uint256 bal = expectedBalance[who];
        if (bal == 0) return;
        amount = _bound(amount, 0, bal);
        vm.prank(who);
        (bool ok, ) = address(proxy).call(abi.encodeWithSignature("withdraw(uint256)", amount));
        if (ok) {
            expectedBalance[who] = bal - amount;
        }
    }

    function actPause() external {
        if (_paused()) return;
        // guardian pauses
        vm.prank(guardianEOA);
        (bool ok, ) = address(proxy).call(abi.encodeWithSignature("pause()"));
        ok; // ignore result; if revert, state unchanged
    }

    function actUnpause() external {
        if (!_paused()) return;
        // admin unpauses
        vm.prank(adminEOA);
        (bool ok, ) = address(proxy).call(abi.encodeWithSignature("unpause()"));
        ok; // ignore result
    }

    function actAdminTryFallback(uint256 seed) external {
        seed; // unused but included to vary call shapes if needed
        // Attempt to call implementation function as admin (ProxyAdmin is the proxy admin)
        // We prank as the proxy admin address to ensure msg.sender == admin
        vm.prank(address(proxyAdmin));
        (bool ok, ) = address(proxy).call(abi.encodeWithSignature("deposit(uint256)", uint256(1)));
        if (ok) {
            adminFallbackSuccess = true; // should never be set true
        }
    }

    function actUpgradeOnce() external {
        if (upgraded) return;
        // Deploy V2 and upgrade via ProxyAdmin owner (adminEOA)
        ExampleV2Upgradeable v2 = new ExampleV2Upgradeable();
        bytes memory initV2 = abi.encodeWithSignature("initializeV2(uint256)", uint256(42));
        vm.prank(adminEOA);
        try proxyAdmin.upgradeAndCall(proxy, address(v2), initV2) {
            upgraded = true;
            // version should jump to >= previous
            uint256 nowV = _version();
            if (nowV >= lastSeenVersion) {
                lastSeenVersion = nowV;
            }
        } catch {}
    }

    // local bound utility (inclusive bounds)
    function _bound(uint256 x, uint256 min, uint256 max) internal pure returns (uint256) {
        if (min > max) {
            (min, max) = (max, min);
        }
        if (max == type(uint256).max && min == 0) return x;
        uint256 span = max - min + 1;
        if (span == 0) return min; // overflow case (shouldn't happen with reasonable inputs)
        uint256 m = x % span;
        return min + m;
    }
}

contract InvariantHarnessTest is StdInvariant, Test {
    TransparentUpgradeableProxy internal proxy;
    ProxyAdmin internal proxyAdmin;
    ExampleV1Upgradeable internal v1;

    ProxyHandler internal handler;
    address[] internal actors;

    function setUp() public {
        // set up system
        address adminEOA = address(this); // test contract acts as admin for simplicity
        address guardianEOA = address(0xBEEF);
        proxyAdmin = new ProxyAdmin(adminEOA);
        v1 = new ExampleV1Upgradeable();
        bytes memory initData = abi.encodeWithSignature("initialize(address,address)", adminEOA, guardianEOA);
        proxy = new TransparentUpgradeableProxy(address(v1), address(proxyAdmin), initData);

        // prepare actors (a few distinct EOAs)
        actors.push(address(0x1001));
        actors.push(address(0x1002));
        actors.push(address(0x1003));
        actors.push(address(0x1004));
        for (uint256 i = 0; i < actors.length; i++) {
            vm.deal(actors[i], 100 ether);
        }

        handler = new ProxyHandler(proxy, proxyAdmin, adminEOA, guardianEOA, actors);

        // target the handler for invariants
        targetContract(address(handler));
    }

    // Invariant: expected balances tracked by handler match on-chain balances for all actors
    function invariant_balances_match() public {
        for (uint256 i = 0; i < actors.length; i++) {
            address a = actors[i];
            uint256 exp = handler.expectedBalance(a);
            // use interface of V1 for balanceOf; V2 preserves it
            (bool ok, bytes memory out) = address(proxy).staticcall(abi.encodeWithSignature("balanceOf(address)", a));
            if (ok && out.length >= 32) {
                uint256 onchain = abi.decode(out, (uint256));
                assertEq(onchain, exp, "balance mismatch");
            }
        }
    }

    // Invariant: admin should never be able to hit fallback and succeed
    function invariant_admin_cannot_fallback() public {
        assertTrue(!handler.adminFallbackSuccess(), "admin succeeded via fallback");
    }

    // Invariant: version observed is monotonic non-decreasing across upgrades
    function invariant_version_monotonic() public {
        uint256 current = _version();
        assertGe(current, handler.lastSeenVersion(), "version regressed");
    }

    function _version() internal view returns (uint256 v) {
        (bool ok, bytes memory out) = address(proxy).staticcall(abi.encodeWithSignature("version()"));
        if (ok && out.length >= 32) v = abi.decode(out, (uint256));
    }
}
