// SPDX-License-Identifier: MIT
pragma solidity 0.8.28;

import "forge-std/Script.sol";
import "forge-std/console.sol";

/// @dev Environment variables consumed by this script:
/// - `DEPLOYER` (optional): account broadcasting transactions; defaults to msg.sender.
/// - `PROXY_ADMIN_OWNER` (optional): legacy alias kept for logging; actual ProxyAdmin owner is the deployed timelock.
/// - `APP_OWNER`: address passed to `IPB.initialize` as the business admin.
/// - `PLAYER_ONE`: recipient of the genesis parcel when initializing.
/// - `FEE_RECIPIENT`: address that accrues protocol fees in credits.
/// - `TIMELOCK_MIN_DELAY`: minimum delay in seconds for the timelock (≥48h unless `ALLOW_ZERO_DELAY` is true).
/// - `TIMELOCK_PROPOSER`: Safe (or multisig) that queues upgrades and cancellations.
/// - `TIMELOCK_EXECUTOR`: Safe (or multisig) authorised to execute queued operations.
/// - `TIMELOCK_ADMIN` (optional): helper admin granted DEFAULT_ADMIN_ROLE; set to zero to skip.
/// - `ALLOW_ZERO_DELAY` (optional): boolean flag permitting sub-48h delays for local testing only.

import {IPB} from "../contracts/IPB_Heavy/IPBMaxV1.sol";
import {IPBMaxProxyAdmin} from "../contracts/IPB_Heavy/IPBMaxProxyAdmin.sol";
import {IPBMaxTransparentUpgradeableProxy} from "../contracts/IPB_Heavy/IPBMaxTransparentUpgradeableProxy.sol";
import {TimelockController} from "../contracts/IPB_Heavy/IPBTimelockController.sol";

/// @notice Deploys the IPB implementation, transparent proxy, and accompanying proxy admin.
contract DeployIPBProxy is Script {
    bytes32 internal constant _ADMIN_SLOT = bytes32(uint256(keccak256("eip1967.proxy.admin")) - 1);
    bytes32 internal constant _IMPLEMENTATION_SLOT = bytes32(uint256(keccak256("eip1967.proxy.implementation")) - 1);
    uint256 public constant MINIMUM_DELAY = 48 hours;

    struct DeployConfig {
        address legacyProxyAdminOwner;
        address appOwner;
        address playerOne;
        address feeRecipient;
        address mediaUpdateAdmin;
        uint256 timelockMinDelay;
        address timelockProposer;
        address timelockExecutor;
        address timelockAdmin;
        bool allowZeroDelay;
    }

    /// @notice Entry point for Forge script execution.
    function run()
        external
        returns (address proxy, address proxyAdmin, address implementation, address timelock)
    {
        DeployConfig memory config = DeployConfig({
            legacyProxyAdminOwner: vm.envOr("PROXY_ADMIN_OWNER", address(0)),
            appOwner: vm.envOr("APP_OWNER", address(0)),
            playerOne: vm.envOr("PLAYER_ONE", address(0)),
            feeRecipient: vm.envOr("FEE_RECIPIENT", address(0)),
            mediaUpdateAdmin: vm.envOr("MEDIA_UPDATE_ADMIN", address(0)),
            timelockMinDelay: vm.envOr("TIMELOCK_MIN_DELAY", uint256(48 hours)),
            timelockProposer: vm.envOr("TIMELOCK_PROPOSER", address(0)),
            timelockExecutor: vm.envOr("TIMELOCK_EXECUTOR", address(0)),
            timelockAdmin: vm.envOr("TIMELOCK_ADMIN", address(0)),
            allowZeroDelay: vm.envOr("ALLOW_ZERO_DELAY", false)
        });

        address broadcaster = vm.envOr("DEPLOYER", msg.sender);

        _validateConfig(config);

        console.log("=== IPB Upgradeable Deployment ===");
        console.log("Deployer:", broadcaster);
        console.log("Legacy ProxyAdmin owner tag:", config.legacyProxyAdminOwner);
        console.log("App Admin (initializer):", config.appOwner);
        console.log("Genesis Recipient (playerOne):", config.playerOne);
        console.log("Fee Recipient:", config.feeRecipient);
        console.log("Media Update Admin:", config.mediaUpdateAdmin);
        console.log("Timelock minDelay:", config.timelockMinDelay);
        console.log("Timelock proposer:", config.timelockProposer);
        console.log("Timelock executor:", config.timelockExecutor);
        console.log("Timelock admin helper:", config.timelockAdmin);
        if (config.timelockMinDelay < MINIMUM_DELAY) {
            console.log("[NOTICE] Short delay enabled via ALLOW_ZERO_DELAY for non-production testing.");
        }
        console.log("===================================");

        vm.startBroadcast(broadcaster);
        (proxy, proxyAdmin, implementation, timelock) = _deploy(config);
        vm.stopBroadcast();

        _logSummary(proxy, proxyAdmin, implementation, timelock, config);
    }

    /// @notice Deploys the implementation + proxy using the provided configuration.
    /// @dev Exposed for testing; does not manage broadcaster context.
    function simulateDeploy(DeployConfig memory config)
        external
        returns (address proxy, address proxyAdmin, address implementation, address timelock)
    {
        _validateConfig(config);
        return _deploy(config);
    }

    function _deploy(DeployConfig memory config)
        internal
        returns (address proxy, address proxyAdmin, address implementation, address timelock)
    {
        IPB impl = new IPB();
        implementation = address(impl);

        bytes memory initData = abi.encodeCall(IPB.initialize, (config.appOwner, config.playerOne, config.feeRecipient));

        address[] memory proposers = new address[](1);
        proposers[0] = config.timelockProposer;
        address[] memory executors = new address[](1);
        executors[0] = config.timelockExecutor;

        TimelockController tl = new TimelockController(
            config.timelockMinDelay,
            proposers,
            executors,
            config.timelockAdmin
        );
        timelock = address(tl);

        IPBMaxTransparentUpgradeableProxy proxied = new IPBMaxTransparentUpgradeableProxy(
            implementation,
            timelock,
            initData
        );

        proxy = address(proxied);
        proxyAdmin = _readAdmin(proxy);

        // Set media update admin
        IPB ipbProxy = IPB(payable(proxy));
        ipbProxy.setMediaUpdateAdmin(config.mediaUpdateAdmin);

        return (proxy, proxyAdmin, implementation, timelock);
    }

    function _validateConfig(DeployConfig memory config) internal pure {
        if (config.appOwner == address(0)) revert("APP_OWNER not set");
        if (config.playerOne == address(0)) revert("PLAYER_ONE not set");
        if (config.feeRecipient == address(0)) revert("FEE_RECIPIENT not set");
        if (config.mediaUpdateAdmin == address(0)) revert("MEDIA_UPDATE_ADMIN not set");
        if (config.appOwner == config.timelockProposer || config.appOwner == config.timelockExecutor) {
            revert("Business admin must differ from timelock governance");
        }
        if (config.timelockProposer == address(0)) revert("TIMELOCK_PROPOSER not set");
        if (config.timelockExecutor == address(0)) revert("TIMELOCK_EXECUTOR not set");
        if (config.timelockMinDelay < MINIMUM_DELAY && !config.allowZeroDelay) {
            revert("Timelock delay below minimum; set ALLOW_ZERO_DELAY for local testing");
        }
    }

    function _readAdmin(address proxy) internal view returns (address admin) {
        bytes32 raw = vm.load(proxy, _ADMIN_SLOT);
        admin = address(uint160(uint256(raw)));
    }

    function _logSummary(
        address proxy,
        address proxyAdmin,
        address implementation,
        address timelock,
        DeployConfig memory config
    ) internal view {
        console.log("Proxy deployed at:", proxy);
        console.log("ProxyAdmin deployed at:", proxyAdmin);
        console.log("Implementation deployed at:", implementation);
        console.log("Timelock deployed at:", timelock);

        bytes32 implSlot = vm.load(proxy, _IMPLEMENTATION_SLOT);
        console.log("Implementation slot check:", address(uint160(uint256(implSlot))));

        console.log("ProxyAdmin owner (timelock):", IPBMaxProxyAdmin(proxyAdmin).owner());

        // Log media update admin
        IPB ipbProxy = IPB(payable(proxy));
        console.log("Media Update Admin set to:", ipbProxy.mediaUpdateAdmin());

        TimelockController tl = TimelockController(payable(timelock));
        console.log("Timelock minDelay:", tl.getMinDelay());
        console.log(
            "Timelock proposer role assigned:",
            tl.hasRole(tl.PROPOSER_ROLE(), config.timelockProposer)
        );
        console.log(
            "Timelock executor role assigned:",
            tl.hasRole(tl.EXECUTOR_ROLE(), config.timelockExecutor)
        );
        if (config.legacyProxyAdminOwner != address(0)) {
            console.log("Legacy ProxyAdmin owner tag (for runbooks):", config.legacyProxyAdminOwner);
        }
        console.log("Deployment complete. Remember to record addresses and verify.");
    }
}
