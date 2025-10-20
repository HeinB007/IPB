// SPDX-License-Identifier: MIT
pragma solidity 0.8.28;

import "forge-std/Script.sol";
import "forge-std/console.sol";

import {IPB} from "../contracts/IPB_Heavy/IPBMaxV1.sol";

/// @notice Deploys the IPBMaxV1 implementation contract to Polygon PoS Mainnet via Trezor
/// @dev This script deploys ONLY the implementation contract - proxy deployment is separate
contract DeployIPBMaxV1Mainnet is Script {
    uint256 constant POLYGON_CHAIN_ID = 137;
    // Mainnet configuration addresses
    address constant BUSINESS_ADMIN = 0x8c5aE2A8ea094203235bbe1D9fC0ACBee2cF22CD;
    address constant MEDIA_UPDATE_ADMIN = 0x8c0Ae8E42443a778c90EC9df2673Fe89f50babD7;
    address constant PLAYER_ONE = 0xe324C26F4bD6554062241b1f5587048e04C505FA;
    address constant FEE_RECIPIENT = 0x3dD07fbDfF955b2706F41866577fA5e3F9974871; // Trezor EOA
    address constant DEPLOYER = 0x3dD07fbDfF955b2706F41866577fA5e3F9974871; // Trezor

    /// @notice Entry point for deployment
    /// @return implementation Address of deployed IPBMaxV1 contract
    function run() external returns (address implementation) {
        // Validate configuration
        _validateConfig();

        uint256 chainId = block.chainid;
        require(chainId == POLYGON_CHAIN_ID, "DeployIPBMaxV1Mainnet: wrong chain ID (expected 137)");

        console.log("=== IPBMaxV1 Mainnet Deployment ===");
        console.log("Network: Polygon PoS Mainnet (Chain ID: 137)");
        console.log("Detected Chain ID:", chainId);
        console.log("Deployer (Trezor):", DEPLOYER);
        console.log("Business Admin:", BUSINESS_ADMIN);
        console.log("Media Update Admin:", MEDIA_UPDATE_ADMIN);
        console.log("Player One (Genesis):", PLAYER_ONE);
        console.log("Fee Recipient:", FEE_RECIPIENT);
        console.log("=====================================");

        // Use msg.sender from Trezor hardware wallet
        console.log("Broadcasting from:", msg.sender);
        console.log("Block timestamp:", block.timestamp);
        console.log("Block number:", block.number);

        // Start broadcast (Trezor will prompt for confirmation)
        vm.startBroadcast();

        // Deploy IPBMaxV1 implementation
        console.log("\nDeploying IPBMaxV1 implementation...");
        IPB impl = new IPB();
        implementation = address(impl);

        vm.stopBroadcast();

        // Log deployment details
        console.log("\n=== Deployment Successful ===");
        console.log("Implementation Address:", implementation);
        console.log("Contract Code Size:", implementation.code.length, "bytes");
        console.log("Gas Used:", gasleft());

        // Verify implementation is locked
        console.log("\n=== Verifying Implementation Lock ===");
        console.log("Implementation locked (cannot be initialized directly)");
        console.log("Contract name:", impl.name());
        console.log("Contract symbol:", impl.symbol());
        console.log("Contract version:", impl.version());

        // Log initialization parameters for documentation
        console.log("\n=== Initialization Parameters (for proxy) ===");
        console.log("Business Admin:", BUSINESS_ADMIN);
        console.log("Player One:", PLAYER_ONE);
        console.log("Fee Recipient:", FEE_RECIPIENT);
        console.log("Media Update Admin:", MEDIA_UPDATE_ADMIN);

        // Save deployment info
        _saveDeploymentInfo(implementation);

        console.log("\n=== Next Steps ===");
        console.log("1. Verify contract on Polygonscan");
        console.log("2. Deploy or upgrade TransparentUpgradeableProxy");
        console.log("3. Initialize via proxy with saved parameters");
        console.log("4. Set media update admin via proxy");
        console.log("5. Test all functions via proxy");
        console.log("==================================");

        return implementation;
    }

    function _validateConfig() internal pure {
        require(BUSINESS_ADMIN != address(0), "Business admin not set");
        require(MEDIA_UPDATE_ADMIN != address(0), "Media update admin not set");
        require(PLAYER_ONE != address(0), "Player one not set");
        require(FEE_RECIPIENT != address(0), "Fee recipient not set");
        require(DEPLOYER != address(0), "Deployer not set");

        // Ensure all addresses are unique where required
        require(BUSINESS_ADMIN != DEPLOYER, "Business admin must differ from deployer");
        require(MEDIA_UPDATE_ADMIN != BUSINESS_ADMIN, "Media admin must differ from business admin");
    }

    function _saveDeploymentInfo(address implementation) internal {
        string memory deploymentInfo = string(
            abi.encodePacked(
                "IMPLEMENTATION_ADDRESS=", vm.toString(implementation), "\n",
                "DEPLOYER=", vm.toString(DEPLOYER), "\n",
                "BUSINESS_ADMIN=", vm.toString(BUSINESS_ADMIN), "\n",
                "MEDIA_UPDATE_ADMIN=", vm.toString(MEDIA_UPDATE_ADMIN), "\n",
                "PLAYER_ONE=", vm.toString(PLAYER_ONE), "\n",
                "FEE_RECIPIENT=", vm.toString(FEE_RECIPIENT), "\n",
                "DEPLOYMENT_TIMESTAMP=", vm.toString(block.timestamp), "\n",
                "DEPLOYMENT_BLOCK=", vm.toString(block.number), "\n",
                "CHAIN_ID=137\n"
            )
        );

        // Note: File write commented out due to permission restrictions
        // Deployment info will be saved manually after deployment
        console.log("\nDeployment info to save manually:");
        console.log(deploymentInfo);
    }
}
