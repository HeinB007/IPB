// SPDX-License-Identifier: MIT
pragma solidity 0.8.28;

import "forge-std/Test.sol";
import "forge-std/console.sol";

import {DeployIPBProxy} from "../../script/DeployIPBProxy.s.sol";
import {IPB} from "../../contracts/IPB_Heavy/IPBMaxV1.sol";
import {IPBMaxProxyAdmin} from "../../contracts/IPB_Heavy/IPBMaxProxyAdmin.sol";
import {TimelockController} from "../../contracts/IPB_Heavy/IPBTimelockController.sol";

contract IPBProxyInteractionTest is Test {
    DeployIPBProxy private deployScript;
    IPB private ipb;
    IPBMaxProxyAdmin private proxyAdmin;
    TimelockController private timelock;

    address private proxy;
    address private proxyAdminOwner;
    address private appAdmin;
    address private playerOne;
    address private feeRecipient;

    bytes32 private constant TRANSFER_SIG = keccak256("Transfer(address,address,uint256)");
    bytes32 private constant PARCEL_SUBDIVIDED_SIG = keccak256("ParcelSubdivided(uint256,address,uint256[4])");

    function setUp() public {
        deployScript = new DeployIPBProxy();

        proxyAdminOwner = vm.addr(100);
        appAdmin = vm.addr(101);
        playerOne = vm.addr(102);
        feeRecipient = vm.addr(103);

        console.log("[SETUP] Proxy admin owner:", proxyAdminOwner);
        console.log("[SETUP] App admin:", appAdmin);
        console.log("[SETUP] Player one (genesis owner):", playerOne);
        console.log("[SETUP] Fee recipient:", feeRecipient);

        DeployIPBProxy.DeployConfig memory config = DeployIPBProxy.DeployConfig({
            proxyAdminOwner: proxyAdminOwner,
            appOwner: appAdmin,
            playerOne: playerOne,
            feeRecipient: feeRecipient,
            timelockMinDelay: 0,
            timelockProposer: proxyAdminOwner,
            timelockExecutor: proxyAdminOwner,
            timelockAdmin: address(0)
        });

        (address proxyAddr, address proxyAdminAddr, address implementationAddr, address timelockAddr) = deployScript
            .simulateDeploy(config);

        proxy = proxyAddr;
        proxyAdmin = IPBMaxProxyAdmin(proxyAdminAddr);
        ipb = IPB(payable(proxy));
        timelock = TimelockController(payable(timelockAddr));

        console.log("[SETUP] Proxy deployed at:", proxy);
        console.log("[SETUP] ProxyAdmin deployed at:", address(proxyAdmin));
        console.log("[SETUP] Implementation deployed at:", implementationAddr);
        console.log("[SETUP] ProxyAdmin owner recorded as:", proxyAdmin.owner());
        console.log("[SETUP] Timelock deployed at:", address(timelock));
        console.log("[SETUP] IPB version reported as:", ipb.version());
        console.log("[SETUP] IPB admin:", ipb.admin());
        console.log("[SETUP] IPB feeRecipient:", ipb.feeRecipient());
    }

    function testSubdivideGenesisParcel() public {
        uint256 genesisId = ipb.GENESIS_TOKEN_ID();
        console.log("[TEST] Starting subdivide test for parcel", genesisId);

        // Confirm initial ownership and supply
        address initialOwner = ipb.ownerOf(genesisId);
        console.log("[TEST] Current owner of genesis parcel:", initialOwner);
        console.log("[TEST] Total supply before subdivide:", ipb.totalSupply());

        assertEq(initialOwner, playerOne, "Genesis parcel not owned by playerOne");

        bytes memory subdivideData = abi.encode(genesisId);
        console.log("[TEST] Encoded subdivide calldata length:", subdivideData.length);

        console.log("[TEST] playerOne initiating subdivide via proxy exec");
        console.log("        msg.sender (post-prank) ->", playerOne);
        console.log("        tx.origin  (post-prank) ->", playerOne);
        vm.recordLogs();
        vm.startPrank(playerOne, playerOne);
        console.log("[CALL] ipb.exec(op=1, data) ...");
        bytes memory result = ipb.exec(1, subdivideData);
        vm.stopPrank();
        console.log("[CALL] ipb.exec completed");
        console.log("[TEST] exec returned bytes length:", result.length);

        console.log("[TEST] === Events emitted during exec ===");
        _logRecordedEvents(vm.getRecordedLogs());

        uint256 supplyAfter = ipb.totalSupply();
        console.log("[TEST] Total supply after subdivide:", supplyAfter);
        console.log("[TEST] Total burned after subdivide:", ipb.totalBurned());
        console.log("[TEST] Next token id after subdivide:", ipb.nextTokenId());

        // Expect genesis burned, four parcels minted
        assertEq(supplyAfter, 4, "Unexpected supply after subdivide");
        assertEq(ipb.totalBurned(), 1, "Genesis parcel should be burned");

        for (uint256 i = 0; i < 4; i++) {
            uint256 childId = genesisId + 1 + i;
            address childOwner = ipb.ownerOf(childId);
            console.log("[TEST] Child parcel", childId, "owned by", childOwner);
            assertEq(childOwner, playerOne, "Child parcel not owned by playerOne");
        }
    }

    function _logRecordedEvents(Vm.Log[] memory entries) internal view {
        if (entries.length == 0) {
            console.log("[TEST] (no events emitted)");
            return;
        }

        for (uint256 i = 0; i < entries.length; ++i) {
            Vm.Log memory logEntry = entries[i];
            bytes32 sig = logEntry.topics[0];

            if (sig == TRANSFER_SIG) {
                address from = address(uint160(uint256(logEntry.topics[1])));
                address to = address(uint160(uint256(logEntry.topics[2])));
                uint256 tokenId = uint256(logEntry.topics[3]);
                console.log("  [Transfer] from", from);
                console.log("  [Transfer] to", to);
                console.log("  [Transfer] tokenId", tokenId);
            } else if (sig == PARCEL_SUBDIVIDED_SIG) {
                uint256 parentId = uint256(logEntry.topics[1]);
                address owner = address(uint160(uint256(logEntry.topics[2])));
                uint256[4] memory childIds = abi.decode(logEntry.data, (uint256[4]));
                console.log("  [ParcelSubdivided] parent", parentId);
                console.log("  [ParcelSubdivided] owner", owner);
                for (uint256 j = 0; j < childIds.length; ++j) {
                    console.log("    childId", childIds[j]);
                }
            } else {
                console.log("  [Unknown event] topic0");
                console.logBytes32(sig);
                console.log("  [Unknown event] raw topics/data logged above");
            }
        }
    }
}
