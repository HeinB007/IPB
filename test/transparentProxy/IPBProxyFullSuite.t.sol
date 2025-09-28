// SPDX-License-Identifier: MIT
pragma solidity 0.8.28;

import "forge-std/Test.sol";
import "forge-std/console.sol";

import {Ownable} from "@openzeppelin/contracts/access/Ownable.sol";
import {DeployIPBProxy} from "../../script/DeployIPBProxy.s.sol";
import {IPB} from "../../contracts/IPB_Heavy/IPBMaxV1.sol";
import {IPBMaxProxyAdmin} from "../../contracts/IPB_Heavy/IPBMaxProxyAdmin.sol";
import {IPBMaxTransparentUpgradeableProxy, IIPBMaxTransparentUpgradeableProxy} from "../../contracts/IPB_Heavy/IPBMaxTransparentUpgradeableProxy.sol";
import {TimelockController} from "../../contracts/IPB_Heavy/IPBTimelockController.sol";

contract IPBProxyFullSuite is Test {
    DeployIPBProxy private deployScript;

    IPB private ipb;
    IPBMaxProxyAdmin private proxyAdmin;
    address private proxy;
    address private implementation;
    TimelockController private timelock;

    address private proxyAdminOwner;
    address private appOwner;
    address private playerOne;
    address private feeRecipient;
    uint256 private timelockDelay;

    bytes32 private constant _ADMIN_SLOT = bytes32(uint256(keccak256("eip1967.proxy.admin")) - 1);
    bytes32 private constant _IMPLEMENTATION_SLOT = bytes32(uint256(keccak256("eip1967.proxy.implementation")) - 1);

    function setUp() public {
        console.log("[SETUP] Initializing comprehensive proxy test suite");

        deployScript = new DeployIPBProxy();

        proxyAdminOwner = vm.addr(1);
        appOwner = vm.addr(2);
        playerOne = vm.addr(3);
        feeRecipient = vm.addr(4);

        console.log("[SETUP] Proxy admin owner:", proxyAdminOwner);
        console.log("[SETUP] App owner:", appOwner);
        console.log("[SETUP] Player one:", playerOne);
        console.log("[SETUP] Fee recipient:", feeRecipient);

        timelockDelay = 0;

        DeployIPBProxy.DeployConfig memory config = DeployIPBProxy.DeployConfig({
            proxyAdminOwner: proxyAdminOwner,
            appOwner: appOwner,
            playerOne: playerOne,
            feeRecipient: feeRecipient,
            timelockMinDelay: timelockDelay,
            timelockProposer: proxyAdminOwner,
            timelockExecutor: proxyAdminOwner,
            timelockAdmin: address(0)
        });

        (address proxyAddr, address proxyAdminAddr, address implementationAddr, address timelockAddr) = deployScript
            .simulateDeploy(config);

        proxy = proxyAddr;
        proxyAdmin = IPBMaxProxyAdmin(proxyAdminAddr);
        ipb = IPB(payable(proxy));
        implementation = implementationAddr;
        timelock = TimelockController(payable(timelockAddr));

        vm.label(proxy, "IPB_Proxy");
        vm.label(proxyAdminAddr, "IPB_ProxyAdmin");
        vm.label(implementation, "IPB_Impl_V1");
        vm.label(timelockAddr, "IPB_Timelock");

        console.log("[SETUP] Proxy deployed at:", proxy);
        console.log("[SETUP] ProxyAdmin deployed at:", address(proxyAdmin));
        console.log("[SETUP] Implementation deployed at:", implementation);
        console.log("[SETUP] ProxyAdmin owner recorded as:", proxyAdmin.owner());
        console.log("[SETUP] Timelock address:", address(timelock));

        bytes32 adminSlot = vm.load(proxy, _ADMIN_SLOT);
        bytes32 implSlot = vm.load(proxy, _IMPLEMENTATION_SLOT);
        console.log("[SETUP] Admin slot raw value:");
        console.logBytes32(adminSlot);
        console.log("[SETUP] Implementation slot raw value:");
        console.logBytes32(implSlot);
    }

    function testInitialState() public {
        console.log("[TEST] Verifying initial state through proxy");

        assertEq(proxyAdmin.owner(), address(timelock), "proxy admin owner mismatch");
        assertEq(timelock.getMinDelay(), timelockDelay, "timelock delay mismatch");
        assertTrue(
            timelock.hasRole(timelock.PROPOSER_ROLE(), proxyAdminOwner),
            "proposer role not assigned"
        );
        assertTrue(
            timelock.hasRole(timelock.EXECUTOR_ROLE(), proxyAdminOwner),
            "executor role not assigned"
        );

        assertEq(ipb.admin(), appOwner, "admin mismatch");
        assertEq(ipb.feeRecipient(), feeRecipient, "fee recipient mismatch");
        assertEq(ipb.ownerOf(ipb.GENESIS_TOKEN_ID()), playerOne, "genesis owner mismatch");
        assertEq(ipb.paused(), false, "paused should default to false");

        console.log("[TEST] admin() ->", ipb.admin());
        console.log("[TEST] feeRecipient() ->", ipb.feeRecipient());
        console.log("[TEST] Genesis parcel owner ->", ipb.ownerOf(ipb.GENESIS_TOKEN_ID()));

        (, , , , , uint8 state,, , , , , string memory name_, string memory desc_, , ) = ipb.getParcel(ipb.GENESIS_TOKEN_ID());
        console.log("[TEST] Genesis parcel state ->", state);
        console.log("[TEST] Genesis parcel name ->", name_);
        console.log("[TEST] Genesis parcel description ->", desc_);

        assertEq(state, uint8(IPB.State.ACTIVE_AVAILABLE), "invalid genesis state");
    }

    function testAdminCanCallThroughProxy() public {
        console.log("[TEST] Admin calling setFeeRecipient through proxy");

        address newRecipient = vm.addr(5);
        console.log("[TEST] New fee recipient ->", newRecipient);

        vm.prank(appOwner, appOwner);
        ipb.setFeeRecipient(newRecipient);

        console.log("[TEST] Updated fee recipient ->", ipb.feeRecipient());
        assertEq(ipb.feeRecipient(), newRecipient, "fee recipient not updated");
    }

    function testNonAdminCannotCallAdminFunction() public {
        console.log("[TEST] Verifying non-admin cannot call admin function");

        address attacker = vm.addr(9);
        console.log("[TEST] Attacker address ->", attacker);

        vm.expectRevert(IPB.Unauthorized.selector);
        vm.prank(attacker, attacker);
        ipb.setFeeRecipient(vm.addr(10));
    }

    function testAdminCannotFallbackToImplementation() public {
        console.log("[TEST] Ensuring proxy admin cannot reach implementation fallback");

        vm.expectRevert(IPBMaxTransparentUpgradeableProxy.ProxyDeniedAdminAccess.selector);
        vm.prank(address(proxyAdmin));
        ipb.version();
    }

    function testUnauthorizedUpgradeReverts() public {
        console.log("[TEST] Ensuring unauthorized upgrade attempts revert");

        address attacker = vm.addr(11);
        console.log("[TEST] Unauthorized caller ->", attacker);

        IPBMockV2 newImpl = new IPBMockV2();
        console.log("[TEST] Mock V2 implementation deployed at ->", address(newImpl));

        vm.expectRevert(abi.encodeWithSelector(Ownable.OwnableUnauthorizedAccount.selector, attacker));
        vm.prank(attacker, attacker);
        proxyAdmin.upgradeAndCall(
            IIPBMaxTransparentUpgradeableProxy(payable(proxy)),
            address(newImpl),
            abi.encodeWithSelector(IPBMockV2.initializeV2.selector, uint256(42))
        );
    }

    function testUpgradeFlowWithStatePreservation() public {
        console.log("[TEST] Performing upgrade via ProxyAdmin and validating state");

        IPBMockV2 newImpl = new IPBMockV2();
        console.log("[TEST] New implementation deployed at ->", address(newImpl));

        uint256 newValue = 777;
        bytes memory upgradeData = abi.encodeWithSelector(IPBMockV2.initializeV2.selector, newValue);
        console.log("[TEST] Prepared upgrade calldata with value ->", newValue);

        vm.expectEmit(true, false, false, true, proxy);
        emit Upgraded(address(newImpl));

        bytes32 predecessor = bytes32(0);
        bytes32 salt = keccak256("upgrade-ipb-v2");
        address target = address(proxyAdmin);
        uint256 value = 0;
        bytes memory callData = abi.encodeWithSelector(
            IPBMaxProxyAdmin.upgradeAndCall.selector,
            IIPBMaxTransparentUpgradeableProxy(payable(proxy)),
            address(newImpl),
            upgradeData
        );

        vm.prank(proxyAdminOwner, proxyAdminOwner);
        timelock.schedule(target, value, callData, predecessor, salt, timelockDelay);

        vm.prank(proxyAdminOwner, proxyAdminOwner);
        timelock.execute(target, value, callData, predecessor, salt);

        console.log("[TEST] Upgrade transaction executed");

        // Verify EIP-1967 slots updated
        bytes32 implSlot = vm.load(proxy, _IMPLEMENTATION_SLOT);
        console.log("[TEST] Implementation slot post-upgrade:");
        console.logBytes32(implSlot);
        assertEq(address(uint160(uint256(implSlot))), address(newImpl), "implementation slot mismatch");

        // Interact with the upgraded implementation through proxy
        IPBMockV2 upgraded = IPBMockV2(payable(proxy));
        console.log("[TEST] upgraded.version2() ->", upgraded.version2());
        console.log("[TEST] upgraded.upgradedValue() ->", upgraded.upgradedValue());

        assertEq(keccak256(bytes(upgraded.version2())), keccak256(bytes("IPB_v2")), "version string mismatch");
        assertEq(upgraded.upgradedValue(), newValue, "upgrade initializer failed");

        // Ensure core state survived upgrade
        assertEq(upgraded.admin(), appOwner, "admin changed after upgrade");
        assertEq(upgraded.feeRecipient(), ipb.feeRecipient(), "fee recipient drifted");
        assertEq(upgraded.ownerOf(upgraded.GENESIS_TOKEN_ID()), playerOne, "genesis owner changed");

        console.log("[TEST] admin() still ->", upgraded.admin());
        console.log("[TEST] feeRecipient() still ->", upgraded.feeRecipient());
        console.log("[TEST] Genesis owner still ->", upgraded.ownerOf(upgraded.GENESIS_TOKEN_ID()));
    }

    event Upgraded(address indexed implementation);
}

contract IPBMockV2 is IPB {
    uint256 public upgradedValue;

    event UpgradeInitialized(uint256 value);

    function initializeV2(uint256 value) external reinitializer(2) {
        upgradedValue = value;
        emit UpgradeInitialized(value);
    }

    function version2() external pure returns (string memory) {
        return "IPB_v2";
    }

    uint256[49] private __gapV2;
}
