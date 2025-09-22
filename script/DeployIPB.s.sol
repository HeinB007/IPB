// SPDX-License-Identifier: MIT
pragma solidity 0.8.28;

import "forge-std/Script.sol";
import "forge-std/console.sol";
import "../contracts/IPB_Heavy/IPBMax.sol";

contract DeployIPB is Script {

    function run() external {
        // Load environment variables
        address playerOne = vm.envAddress("PLAYER_ONE");
        address feeRecipient = vm.envAddress("FEE_RECIPIENT");

        // Fee configuration from environment
        uint16 saleFeeBps = uint16(vm.envUint("SALE_FEE_BPS"));
        uint16 rentFeeBps = uint16(vm.envUint("RENT_FEE_BPS"));
        uint256 subdivideFeeNative = vm.envUint("SUBDIVIDE_FEE_NATIVE");
        uint256 mergeFeeNative = vm.envUint("MERGE_FEE_NATIVE");
        uint256 minFeeNative = vm.envUint("MIN_FEE_NATIVE");

        console.log("=== IPB Deployment Configuration ===");
        console.log("Player One (Genesis NFT recipient):", playerOne);
        console.log("Fee Recipient:", feeRecipient);
        console.log("Sale Fee (BPS):", saleFeeBps);
        console.log("Rent Fee (BPS):", rentFeeBps);
        console.log("Subdivide Fee (Native):", subdivideFeeNative);
        console.log("Merge Fee (Native):", mergeFeeNative);
        console.log("Minimum Fee (Native):", minFeeNative);
        console.log("=====================================");

        // Validate addresses
        require(playerOne != address(0), "PLAYER_ONE cannot be zero address");
        require(feeRecipient != address(0), "FEE_RECIPIENT cannot be zero address");

        // Start broadcasting
        vm.startBroadcast();

        // Deploy IPB contract
        console.log("Deploying IPB contract...");
        IPB ipb = new IPB(playerOne, feeRecipient);

        console.log("IPB deployed at:", address(ipb));
        console.log("Admin:", ipb.admin());
        console.log("Genesis NFT minted to:", playerOne);

        // Configure fees if they differ from defaults
        if (saleFeeBps != 0 || rentFeeBps != 0 || subdivideFeeNative != 0 || mergeFeeNative != 0) {
            console.log("Setting fee configuration...");
            ipb.setFees(saleFeeBps, rentFeeBps, subdivideFeeNative, mergeFeeNative);
            console.log("Fees configured successfully");
        }

        // Set minimum fee if different from default (20 POL)
        if (minFeeNative != 20e18) {
            console.log("Setting minimum fee...");
            ipb.setMinFee(minFeeNative);
            console.log("Minimum fee set to:", minFeeNative);
        }

        vm.stopBroadcast();

        console.log("=== Deployment Summary ===");
        console.log("Contract Address:", address(ipb));
        console.log("Genesis Token ID:", ipb.GENESIS_TOKEN_ID());
        console.log("Next Token ID:", ipb.nextTokenId());
        console.log("Contract Admin:", ipb.admin());
        console.log("Fee Recipient:", ipb.feeRecipient());
        console.log("==========================");

        // Verify contract details
        (address owner, uint32 x1, uint32 y1, uint32 x2, uint32 y2, uint8 state, , , , , , , , , ) = ipb.getParcel(1);
        console.log("Genesis Parcel Owner:", owner);
        console.log("Genesis Parcel Coordinates (x1,y1,x2,y2):");
        console.log(uint256(x1), uint256(y1), uint256(x2), uint256(y2));
        console.log("Genesis Parcel State:", state);

        console.log("Deployment completed successfully!");
        console.log("Remember to:");
        console.log("1. Verify contract on Polygonscan");
        console.log("2. Transfer admin to Gnosis Safe multisig");
        console.log("3. Test basic functionality");
    }
}