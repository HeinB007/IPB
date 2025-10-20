// SPDX-License-Identifier: BUSL-1.1
// Change Date: 2029-01-01
// Additional Use Grant: Non-commercial use permitted
// Interplanetary Billboard

/*
╔═══════════════════════════════════════════════════════════════════════════════════════════════════════════════════════════╗
║                                                                                                                           ║
║                                    ✦ · * ··  ·  *    ✧    ·  *  · ·  ✦   *                                                ║
║                                                                                                                           ║
║     ██╗███╗   ██╗████████╗███████╗██████╗ ██████╗ ██╗      █████╗ ███╗   ██╗███████╗████████╗ █████╗ ██████╗ ██╗   ██╗    ║
║     ██║████╗  ██║╚══██╔══╝██╔════╝██╔══██╗██╔══██╗██║     ██╔══██╗████╗  ██║██╔════╝╚══██╔══╝██╔══██╗██╔══██╗╚██╗ ██╔╝    ║
║     ██║██╔██╗ ██║   ██║   █████╗  ██████╔╝██████╔╝██║     ███████║██╔██╗ ██║█████╗     ██║   ███████║██████╔╝ ╚████╔╝     ║
║     ██║██║╚██╗██║   ██║   ██╔══╝  ██╔══██╗██╔═══╝ ██║     ██╔══██║██║╚██╗██║██╔══╝     ██║   ██╔══██║██╔══██╗  ╚██╔╝      ║
║     ██║██║ ╚████║   ██║   ███████╗██║  ██║██║     ███████╗██║  ██║██║ ╚████║███████╗   ██║   ██║  ██║██║  ██║   ██║       ║
║     ╚═╝╚═╝  ╚═══╝   ╚═╝   ╚══════╝╚═╝  ╚═╝╚═╝     ╚══════╝╚═╝  ╚═╝╚═╝  ╚═══╝╚══════╝   ╚═╝   ╚═╝  ╚═╝╚═╝  ╚═╝   ╚═╝       ║
║                                                                                                                           ║
║                   ██████╗ ██╗██╗     ██╗     ██████╗  ██████╗  █████╗ ██████╗ ██████╗                                     ║
║                   ██╔══██╗██║██║     ██║     ██╔══██╗██╔═══██╗██╔══██╗██╔══██╗██╔══██╗                                    ║
║                   ██████╔╝██║██║     ██║     ██████╔╝██║   ██║███████║██████╔╝██║  ██║                                    ║
║                   ██╔══██╗██║██║     ██║     ██╔══██╗██║   ██║██╔══██║██╔══██╗██║  ██║                                    ║
║                   ██████╔╝██║███████╗███████╗██████╔╝╚██████╔╝██║  ██║██║  ██║██████╔╝                                    ║
║                   ╚═════╝ ╚═╝╚══════╝╚══════╝╚═════╝  ╚═════╝ ╚═╝  ╚═╝╚═╝  ╚═╝╚═════╝                                     ║
║                                                                                                                           ║
║  ═════════════════════════════════════════════════════════════════════════════════════════════════════════════════════    ║
║                                                                                                                           ║
║                                       ╔═══════════════════════════════════════════════╗                                   ║
║                                       ║                                               ║                                   ║
║                                       ║      ★  BE PART OF CRYPTO HISTORY  ★          ║                                   ║
║                                       ║                                               ║                                   ║
║                                       ║        Decentralized Digital Billboard        ║                                   ║
║                                       ║                                               ║                                   ║
║                                       ╚═══════════════════════════════════════════════╝                                   ║
║                                                                                                                           ║
║                                    *   ·  ✧   ·    *    ·  ✦  ·    *   ·  ✧                                               ║
║                                                                                                                           ║
╚═══════════════════════════════════════════════════════════════════════════════════════════════════════════════════════════╝
*/

pragma solidity 0.8.28;

import {ERC1967Proxy} from "@openzeppelin/contracts/proxy/ERC1967/ERC1967Proxy.sol";
import {ERC1967Utils} from "@openzeppelin/contracts/proxy/ERC1967/ERC1967Utils.sol";
import {IERC1967} from "@openzeppelin/contracts/interfaces/IERC1967.sol";
import {IPBMaxProxyAdmin} from "./IPBMaxProxyAdmin.sol";

// ═══════════════════════════════════════════════════════════════════════════════════════════════
//                                        INTERFACES
// ═══════════════════════════════════════════════════════════════════════════════════════════════

/**
 * @dev ABI surface for the IPBMax transparent proxy. The proxy does not expose this interface in
 *      its own ABI, so management tooling interacts with it through this type to avoid selector
 *      clashes with the implementation.
 */
interface IIPBMaxTransparentUpgradeableProxy is IERC1967 {
    function upgradeToAndCall(address newImplementation, bytes calldata data) external payable;
}

// ═══════════════════════════════════════════════════════════════════════════════════════════════
//                              TRANSPARENT UPGRADEABLE PROXY
// ═══════════════════════════════════════════════════════════════════════════════════════════════

/**
 * @title IPBMaxTransparentUpgradeableProxy
 * @notice Thin wrapper around OpenZeppelin's TransparentUpgradeableProxy tailored for the IPBMax
 *         deployment. Deploys an `IPBMaxProxyAdmin` owned by `initialOwner` and delegates all
 *         non-admin calls to the implementation. The admin account can only execute upgrade
 *         operations, never application logic.
 *
 * @dev This proxy follows the transparent proxy pattern where:
 *      - Admin calls are restricted to upgrade operations only
 *      - All other calls are delegated to the implementation contract
 *      - Admin slot self-healing ensures security even if storage corruption occurs
 */
contract IPBMaxTransparentUpgradeableProxy is ERC1967Proxy {

    // ═══════════════════════════════════════════════════════════════════════════════════════════
    //                                    STATE VARIABLES
    // ═══════════════════════════════════════════════════════════════════════════════════════════

    /**
     * @dev Address of the proxy admin contract. Stored as immutable for gas efficiency
     *      and to prevent storage slot manipulation attacks.
     */
    address private immutable _admin;

    // ═══════════════════════════════════════════════════════════════════════════════════════════
    //                                        ERRORS
    // ═══════════════════════════════════════════════════════════════════════════════════════════

    /// @dev Thrown when admin tries to call a function other than upgradeToAndCall
    error ProxyDeniedAdminAccess();

    /// @dev Thrown when logic or initialOwner address is zero
    error ZeroAddress();

    /// @dev Thrown when initialization data is empty
    error MissingInitData();

    /// @dev Thrown when logic address does not contain contract code
    error NonContractLogic();

    // ═══════════════════════════════════════════════════════════════════════════════════════════
    //                                        EVENTS
    // ═══════════════════════════════════════════════════════════════════════════════════════════

    /**
     * @dev Emitted when the proxy is deployed with admin and implementation addresses.
     * @param admin Address of the proxy admin contract
     * @param implementation Address of the initial implementation contract
     */
    event ProxyDeployed(address admin, address implementation);

    /**
     * @dev Emitted when admin slot self-healing occurs (security feature).
     * @param previous The incorrect admin address found in storage
     * @param expected The correct admin address that was restored
     */
    event AdminSlotSelfHealed(address previous, address expected);

    // ═══════════════════════════════════════════════════════════════════════════════════════════
    //                                      CONSTRUCTOR
    // ═══════════════════════════════════════════════════════════════════════════════════════════

    /**
     * @notice Deploys the transparent proxy with initial implementation and admin.
     * @dev Creates a new IPBMaxProxyAdmin owned by initialOwner and initializes the implementation.
     *
     * @param _logic Address of the initial implementation contract
     * @param initialOwner Address that will own the ProxyAdmin (typically a timelock or multisig)
     * @param _data Initialization calldata to be sent to the implementation
     */
    constructor(
        address _logic,
        address initialOwner,
        bytes memory _data
    )
        payable
        ERC1967Proxy(_logic, _data)
    {
        // Validate inputs
        if (_logic == address(0) || initialOwner == address(0)) revert ZeroAddress();
        if (_logic.code.length == 0) revert NonContractLogic();
        if (_data.length == 0) revert MissingInitData();

        // Deploy admin contract and set it as the proxy admin
        _admin = address(new IPBMaxProxyAdmin(initialOwner));
        ERC1967Utils.changeAdmin(_proxyAdmin());

        emit ProxyDeployed(_proxyAdmin(), ERC1967Utils.getImplementation());
    }

    // ═══════════════════════════════════════════════════════════════════════════════════════════
    //                                   INTERNAL FUNCTIONS
    // ═══════════════════════════════════════════════════════════════════════════════════════════

    /**
     * @dev Returns the address of the proxy admin.
     * @return The immutable admin address
     */
    function _proxyAdmin() internal view virtual returns (address) {
        return _admin;
    }

    // ═══════════════════════════════════════════════════════════════════════════════════════════
    //                                   EXTERNAL FUNCTIONS
    // ═══════════════════════════════════════════════════════════════════════════════════════════

    /**
     * @notice Returns the address of the proxy admin contract.
     * @return The admin contract address
     */
    function proxyAdmin() external view returns (address) {
        return _proxyAdmin();
    }

    /**
     * @notice Returns the address of the current implementation.
     * @return The implementation contract address
     */
    function currentImplementation() external view returns (address) {
        return ERC1967Utils.getImplementation();
    }

    // ═══════════════════════════════════════════════════════════════════════════════════════════
    //                                   FALLBACK LOGIC
    // ═══════════════════════════════════════════════════════════════════════════════════════════

    /**
     * @dev Fallback function that delegates calls to the implementation.
     *      If the caller is the admin, only upgradeToAndCall is permitted.
     *      Includes self-healing mechanism for admin slot corruption.
     */
    function _fallback() internal virtual override {
        if (msg.sender == _proxyAdmin()) {
            // Admin path: validate and potentially heal admin slot
            address expected = _proxyAdmin();
            address slotAdmin = ERC1967Utils.getAdmin();

            if (slotAdmin != expected) {
                ERC1967Utils.changeAdmin(expected);
                emit AdminSlotSelfHealed(slotAdmin, expected);
            }

            // Only allow upgradeToAndCall selector
            if (msg.sig != IIPBMaxTransparentUpgradeableProxy.upgradeToAndCall.selector) {
                revert ProxyDeniedAdminAccess();
            }

            _dispatchUpgradeToAndCall();
        } else {
            // Non-admin path: delegate to implementation
            super._fallback();
        }
    }

    /**
     * @dev Handles the upgradeToAndCall operation by decoding calldata and upgrading.
     *      Only callable by admin through the _fallback function.
     */
    function _dispatchUpgradeToAndCall() private {
        (address newImplementation, bytes memory data) = abi.decode(msg.data[4:], (address, bytes));
        ERC1967Utils.upgradeToAndCall(newImplementation, data);
    }
}
