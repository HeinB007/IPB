// SPDX-License-Identifier: MIT
pragma solidity 0.8.28;

import "forge-std/Script.sol";
import "forge-std/console.sol";
import {DeployIPBProxy} from "./DeployIPBProxy.s.sol";
import {IPB} from "../contracts/IPB_Heavy/IPBMaxV1.sol";

/// @notice Simplified deployment script for local testing
/// @dev Inherits from DeployIPBProxy and provides convenient local deployment
/// @custom:usage forge script script/DeployLocalIPB.s.sol:DeployLocalIPB --rpc-url http://localhost:8545 --broadcast -vvv
contract DeployLocalIPB is Script {

    /// @notice Main deployment function for local testing
    /// @dev Uses environment variables from .env-local
    function run() external {
        console.log("=== IPB Local Deployment Script ===");
        console.log("");

        // Get deployer account
        uint256 deployerPrivateKey = vm.envUint("PRIVATE_KEY");
        address deployer = vm.addr(deployerPrivateKey);

        console.log("Deployer:", deployer);
        console.log("Chain ID:", block.chainid);
        console.log("");

        // Check balance
        uint256 balance = deployer.balance;
        console.log("Deployer balance:", balance / 1e18, "ETH");

        if (balance < 1 ether) {
            console.log("WARNING: Deployer balance is low. Ensure you have enough ETH for deployment.");
        }

        console.log("");
        console.log("Deploying IPBMax Transparent Proxy...");
        console.log("");

        // Use the parent DeployIPBProxy script
        DeployIPBProxy deployScript = new DeployIPBProxy();

        vm.startBroadcast(deployerPrivateKey);

        (
            address proxy,
            address proxyAdmin,
            address implementation,
            address timelock
        ) = deployScript.run();

        vm.stopBroadcast();

        // Configure media update system for local development
        console.log("");
        console.log("=== Configuring Media Update System ===");
        console.log("");

        // Use Account 5 (0x9965507D1a55bcC2695C58ba16FB37d819B0A4dc) as dedicated media server admin
        address mediaServerAdmin = 0x9965507D1a55bcC2695C58ba16FB37d819B0A4dc;
        console.log("Setting Media Update Admin to:", mediaServerAdmin);
        console.log("(Foundry Account 5 - Dedicated for media server operations)");
        console.log("");

        // Re-start broadcast to execute configuration
        vm.startBroadcast(deployerPrivateKey);

        // Set media update admin using the proxy interface
        IPB proxyIPB = IPB(payable(proxy));
        proxyIPB.setMediaUpdateAdmin(mediaServerAdmin);

        console.log("Media update admin configured successfully");

        vm.stopBroadcast();

        // Output deployment summary
        _logLocalDeploymentSummary(proxy, proxyAdmin, implementation, timelock, deployer, mediaServerAdmin);
    }

    /// @notice Logs a user-friendly deployment summary for local development
    function _logLocalDeploymentSummary(
        address proxy,
        address proxyAdmin,
        address implementation,
        address timelock,
        address deployer,
        address mediaServerAdmin
    ) internal view {
        console.log("");
        console.log("========================================");
        console.log("  LOCAL DEPLOYMENT COMPLETE");
        console.log("========================================");
        console.log("");
        console.log("Contract Addresses:");
        console.log("-------------------");
        console.log("Proxy (USE THIS):", proxy);
        console.log("ProxyAdmin:      ", proxyAdmin);
        console.log("Implementation:  ", implementation);
        console.log("Timelock:        ", timelock);
        console.log("");
        console.log("Key Information:");
        console.log("----------------");
        console.log("Deployer:        ", deployer);
        console.log("Chain ID:        ", block.chainid);
        console.log("Block Number:    ", block.number);
        console.log("");
        console.log("Frontend Configuration:");
        console.log("----------------------");
        console.log("Update your .env file with:");
        console.log("");
        console.log("CONTRACT_ADDRESS=%s", proxy);
        console.log("RPC_URL=http://localhost:8545");
        console.log("");
        console.log("ABI Generation:");
        console.log("---------------");
        console.log("Run these commands to update the frontend ABI:");
        console.log("1. cd IPB && forge build contracts/IPB_Heavy/IPBMaxV1.sol");
        console.log("2. jq '.abi' out/IPBMaxV1.sol/IPB.json > ../ABI.json");
        console.log("3. cp ../ABI.json ../frontEnd/vue-app/src/abis/");
        console.log("");
        console.log("Testing the Deployment:");
        console.log("----------------------");
        console.log("# Check implementation version");
        console.log("cast call %s \"name()(string)\" --rpc-url http://localhost:8545", proxy);
        console.log("");
        console.log("# Check owner of parcel #1 (genesis parcel)");
        console.log("cast call %s \"ownerOf(uint256)(address)\" 1 --rpc-url http://localhost:8545", proxy);
        console.log("");
        console.log("# Get parcel details");
        console.log("cast call %s \"getParcel(uint256)\" 1 --rpc-url http://localhost:8545", proxy);
        console.log("");
        console.log("Media Server Configuration:");
        console.log("--------------------------");
        console.log("Media Update Admin:  ", mediaServerAdmin);
        console.log("Account:              Foundry Account 5");
        console.log("Private Key:          0x8b3a350cf5c34c9194ca85829a2df0ec3153be0318b5e2d3348e872092edffba");
        console.log("");
        console.log("Update .env.local with:");
        console.log("SERVER_WALLET_PRIVATE_KEY=0x8b3a350cf5c34c9194ca85829a2df0ec3153be0318b5e2d3348e872092edffba");
        console.log("");
        console.log("Next Steps:");
        console.log("-----------");
        console.log("1. Update frontend .env with CONTRACT_ADDRESS above");
        console.log("2. Generate and copy ABI using commands above");
        console.log("3. Start media server: cd parcel-media-server && npm start");
        console.log("4. Start frontend: cd frontEnd/vue-app && npm run dev");
        console.log("5. Connect MetaMask to localhost:8545 (chainId: 31337)");
        console.log("6. Import test account #0 to MetaMask using PRIVATE_KEY from .env-local");
        console.log("");
        console.log("========================================");
    }
}