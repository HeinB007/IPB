// SPDX-License-Identifier: MIT
pragma solidity 0.8.28;

import "forge-std/Test.sol";
import "forge-std/console.sol";

import {TransparentUpgradeableProxy} from "../../contracts/transparentProxy/TransparentProxy.sol";
import {ProxyAdmin} from "../../contracts/transparentProxy/ProxyAdmin.sol";
import {ExampleV1Upgradeable} from "../../contracts/transparentProxy/examples/ExampleV1Upgradeable.sol";
import {ExampleV2Upgradeable} from "../../contracts/transparentProxy/examples/ExampleV2Upgradeable.sol";

/// ProxyCore.t.sol
/// Thoroughly commented core tests around the transparent proxy mechanics:
/// - EIP-1967 admin/implementation slots
/// - Transparent fallback (admin denied; users delegate)
/// - Admin-only getters/mutations surface (via ProxyAdmin)
/// - Upgrades and events
contract ProxyCoreTest is Test {
    // EIP-1967 slots (for direct slot reads in assertions)
    bytes32 private constant IMPLEMENTATION_SLOT = 0x360894a13ba1a3210667c828492db98dca3e2076cc3735a920a3ca505d382bbc;
    bytes32 private constant ADMIN_SLOT         = 0xb53127684a568b3173ae13b9f8a6016e243e63b6e8ee1178d6a717850b5d6103;

    // Test actors
    address internal adminEOA   = address(0xA11CE);
    address internal guardianEOA= address(0xBEEF);
    address internal user       = address(0xCAFE);

    // System under test
    ProxyAdmin internal proxyAdmin;          // Upgrade rights holder (admin)
    TransparentUpgradeableProxy internal proxy; // The proxy under test
    ExampleV1Upgradeable internal v1;        // Initial implementation

    // Re-declare proxy events locally so we can expectEmit
    event Upgraded(address indexed implementation);
    event AdminChanged(address previousAdmin, address newAdmin);

    function setUp() public {
        // Label addresses for readable traces
        vm.label(adminEOA, "AdminEOA");
        vm.label(guardianEOA, "GuardianEOA");
        vm.label(user, "User");

        // 1) Deploy ProxyAdmin owned by adminEOA
        proxyAdmin = new ProxyAdmin(adminEOA);
        vm.label(address(proxyAdmin), "ProxyAdmin");

        // 2) Deploy V1 implementation (constructor locks initializers)
        v1 = new ExampleV1Upgradeable();
        vm.label(address(v1), "ExampleV1");

        // 3) Encode initializer for V1 and deploy proxy with ProxyAdmin as admin
        bytes memory initData = abi.encodeWithSelector(ExampleV1Upgradeable.initialize.selector, adminEOA, guardianEOA);
        proxy = new TransparentUpgradeableProxy(address(v1), address(proxyAdmin), initData);
        vm.label(address(proxy), "TransparentProxy");

        // 4) Fund user if needed for future value transfers (not required here)
        vm.deal(user, 10 ether);
    }

    /// Helper: cast proxy as V1 interface for user/admin calls
    function P_asV1() internal view returns (ExampleV1Upgradeable) {
        return ExampleV1Upgradeable(address(proxy));
    }

    /// Verify EIP-1967 slots on deployment are set correctly
    function test_slots_initialized_on_deploy() public {
        // Admin slot should hold ProxyAdmin address
        address adminInSlot = address(uint160(uint256(vm.load(address(proxy), ADMIN_SLOT))));
        assertEq(adminInSlot, address(proxyAdmin), "admin slot mismatch");

        // Implementation slot should hold V1 address
        address implInSlot = address(uint160(uint256(vm.load(address(proxy), IMPLEMENTATION_SLOT))));
        assertEq(implInSlot, address(v1), "impl slot mismatch");
    }

    /// Non-admin calls must transparently delegate to implementation
    function test_user_delegates_via_fallback() public {
        // user deposits through proxy; should update V1 storage via delegatecall
        vm.prank(user);
        P_asV1().deposit(123);
        assertEq(P_asV1().balanceOf(user), 123, "user balance not updated");
    }

    /// Admin cannot hit fallback; attempts to call implementation via proxy revert
    function test_admin_denied_fallback() public {
        // Simulate admin as the ProxyAdmin contract (admin == ProxyAdmin address)
        vm.prank(address(proxyAdmin));
        vm.expectRevert(TransparentUpgradeableProxy.ProxyDeniedAdminAccess.selector);
        P_asV1().deposit(1);
    }

    /// Admin-only getters should be callable by admin and revert for non-admins
    function test_admin_only_getters() public {
        // Non-admin trying to read admin() should revert (proxy enforces ifAdmin)
        vm.expectRevert(TransparentUpgradeableProxy.ProxyOnlyAdmin.selector);
        this._readProxyAdminAs(user);

        // Admin (ProxyAdmin contract) can read
        address readByAdmin = this._readProxyAdminAs(address(proxyAdmin));
        assertEq(readByAdmin, address(proxyAdmin));
    }

    /// changeProxyAdmin via ProxyAdmin should update EIP-1967 admin slot and emit AdminChanged
    function test_change_proxy_admin_updates_slot_and_emits() public {
        address newAdmin = address(0xDD01);

        // Expect AdminChanged(previous, new) on the proxy
        vm.expectEmit(true, true, false, false, address(proxy));
        emit AdminChanged(address(proxyAdmin), newAdmin);

        // Only ProxyAdmin owner may execute admin change
        vm.prank(adminEOA);
        proxyAdmin.changeProxyAdmin(proxy, newAdmin);

        // Slot updated
        address adminInSlot = address(uint160(uint256(vm.load(address(proxy), ADMIN_SLOT))));
        assertEq(adminInSlot, newAdmin, "admin slot not updated");
    }

    /// Upgrading the implementation should update the implementation slot and emit Upgraded
    function test_upgrade_updates_slot_and_emits() public {
        // Deploy V2
        ExampleV2Upgradeable v2 = new ExampleV2Upgradeable();

        // Expect Upgraded(newImpl) on the proxy
        vm.expectEmit(true, false, false, false, address(proxy));
        emit Upgraded(address(v2));

        // Owner of ProxyAdmin triggers the upgrade route
        vm.prank(adminEOA);
        proxyAdmin.upgrade(proxy, address(v2));

        // Slot updated
        address implInSlot = address(uint160(uint256(vm.load(address(proxy), IMPLEMENTATION_SLOT))));
        assertEq(implInSlot, address(v2), "impl slot not updated to V2");
    }

    /// Internal helper to exercise proxy.admin() with caller control
    function _readProxyAdminAs(address caller) external returns (address) {
        vm.prank(caller);
        // Call admin() which is ifAdmin-gated; cast not needed since `proxy` is typed
        return proxy.admin();
    }
}
