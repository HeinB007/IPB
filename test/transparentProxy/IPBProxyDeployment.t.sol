// SPDX-License-Identifier: MIT
pragma solidity 0.8.28;

import "forge-std/Test.sol";

import {DeployIPBProxy} from "../../script/DeployIPBProxy.s.sol";
import {IPB} from "../../contracts/IPB_Heavy/IPBMaxV1.sol";
import {IPBMaxProxyAdmin} from "../../contracts/IPB_Heavy/IPBMaxProxyAdmin.sol";
import {IPBMaxTransparentUpgradeableProxy} from "../../contracts/IPB_Heavy/IPBMaxTransparentUpgradeableProxy.sol";
import {TimelockController} from "../../contracts/IPB_Heavy/IPBTimelockController.sol";

contract IPBProxyDeploymentTest is Test {
    DeployIPBProxy private deployScript;

    bytes32 private constant _ADMIN_SLOT = bytes32(uint256(keccak256("eip1967.proxy.admin")) - 1);
    bytes32 private constant _IMPLEMENTATION_SLOT = bytes32(uint256(keccak256("eip1967.proxy.implementation")) - 1);

    function setUp() public {
        deployScript = new DeployIPBProxy();
    }

    function testDeploymentFlow() public {
        DeployIPBProxy.DeployConfig memory config = DeployIPBProxy.DeployConfig({
            proxyAdminOwner: address(0xA11CE),
            appOwner: address(0xB0B),
            playerOne: address(0xC0FFEE),
            feeRecipient: address(0xDAD),
            timelockMinDelay: 0,
            timelockProposer: address(0xA11CE),
            timelockExecutor: address(0xA11CE),
            timelockAdmin: address(0)
        });

        (address proxyAddr, address proxyAdminAddr, address implementationAddr, address timelockAddr) = deployScript
            .simulateDeploy(config);

        assertTrue(proxyAddr != address(0), "proxy address zero");
        assertTrue(proxyAdminAddr != address(0), "proxy admin zero");
        assertTrue(implementationAddr != address(0), "implementation zero");

        // Check admin slot matches recorded proxy admin address
        bytes32 adminSlot = vm.load(proxyAddr, _ADMIN_SLOT);
        assertEq(address(uint160(uint256(adminSlot))), proxyAdminAddr, "admin slot mismatch");

        // Check implementation slot matches deployed implementation
        bytes32 implSlot = vm.load(proxyAddr, _IMPLEMENTATION_SLOT);
        assertEq(address(uint160(uint256(implSlot))), implementationAddr, "implementation slot mismatch");

        // Validate proxy admin ownership via timelock
        IPBMaxProxyAdmin proxyAdmin = IPBMaxProxyAdmin(proxyAdminAddr);
        assertEq(proxyAdmin.owner(), timelockAddr, "proxy admin owner mismatch");
        TimelockController timelock = TimelockController(payable(timelockAddr));
        assertEq(timelock.getMinDelay(), config.timelockMinDelay, "timelock delay mismatch");
        assertTrue(
            timelock.hasRole(timelock.PROPOSER_ROLE(), config.timelockProposer),
            "timelock proposer role missing"
        );
        assertTrue(
            timelock.hasRole(timelock.EXECUTOR_ROLE(), config.timelockExecutor),
            "timelock executor role missing"
        );

        // Interact with proxied IPB contract
        IPB proxied = IPB(payable(proxyAddr));
        assertEq(proxied.admin(), config.appOwner, "admin mismatch");
        assertEq(proxied.feeRecipient(), config.feeRecipient, "fee recipient mismatch");
        assertEq(proxied.ownerOf(proxied.GENESIS_TOKEN_ID()), config.playerOne, "genesis parcel owner mismatch");
        assertEq(proxied.paused(), false, "paused flag incorrect");

        // Ensure genesis parcel metadata seeded correctly
        (, , , , , uint8 state,, , , , , string memory name_, string memory desc_, , ) = proxied.getParcel(proxied.GENESIS_TOKEN_ID());
        assertEq(state, uint8(IPB.State.ACTIVE_AVAILABLE), "genesis state invalid");
        assertEq(keccak256(bytes(name_)), keccak256(bytes("Genesis Parcel")), "genesis name mismatch");
        assertEq(keccak256(bytes(desc_)), keccak256(bytes("The original 8192x8192 parcel.")), "genesis description mismatch");

        // Admin cannot fallback into implementation
        vm.expectRevert(IPBMaxTransparentUpgradeableProxy.ProxyDeniedAdminAccess.selector);
        vm.prank(proxyAdminAddr);
        proxied.version();

        // Regular caller can reach the implementation
        assertEq(keccak256(bytes(proxied.version())), keccak256(bytes("IPB_v1")), "version mismatch");
    }
}
