// SPDX-License-Identifier: MIT
pragma solidity 0.8.28;

/// @title TransparentUpgradeableProxy (lean, OZ-compatible surface)
/// @notice Minimal, production-hardened transparent proxy patterned after EIP-1967 and OpenZeppelin
/// - Admin has ONLY upgrade/admin functions; admin cannot reach implementation via fallback
/// - Users interact with the implementation through delegatecall
/// - Emits standard events for tool/explorer compatibility
contract TransparentUpgradeableProxy {
    // --- EIP-1967 slots (keccak256("eip1967.proxy.implementation") - 1, keccak256("eip1967.proxy.admin") - 1)
    bytes32 private constant _IMPLEMENTATION_SLOT = 0x360894a13ba1a3210667c828492db98dca3e2076cc3735a920a3ca505d382bbc;
    bytes32 private constant _ADMIN_SLOT = 0xb53127684a568b3173ae13b9f8a6016e243e63b6e8ee1178d6a717850b5d6103;

    // --- Events (standardized, recognized by block explorers)
    event Upgraded(address indexed implementation);
    event AdminChanged(address previousAdmin, address newAdmin);

    error ProxyDeniedAdminAccess();
    error ProxyOnlyAdmin();
    error ProxyInvalidImplementation();

    constructor(address _logic, address _admin, bytes memory _data) payable {
        _setAdmin(_admin);
        _upgradeTo(_logic);
        if (_data.length > 0) {
            (bool ok, bytes memory ret) = _delegatecall(_logic, _data);
            if (!ok) {
                assembly {
                    revert(add(ret, 0x20), mload(ret))
                }
            }
        }
    }

    // --- Admin-only view helpers (standard OZ interface)
    function admin() external ifAdmin returns (address) {
        return _getAdmin();
    }

    function implementation() external ifAdmin returns (address impl) {
        impl = _implementation();
    }

    // --- Admin-only mutation
    function changeAdmin(address newAdmin) external ifAdmin {
        address prev = _getAdmin();
        _setAdmin(newAdmin);
        emit AdminChanged(prev, newAdmin);
    }

    function upgradeTo(address newImplementation) external ifAdmin {
        _upgradeTo(newImplementation);
    }

    function upgradeToAndCall(address newImplementation, bytes calldata data) external payable ifAdmin {
        _upgradeTo(newImplementation);
        (bool ok, bytes memory ret) = _delegatecall(newImplementation, data);
        if (!ok) {
            assembly {
                revert(add(ret, 0x20), mload(ret))
            }
        }
    }

    // --- Fallback/receive: delegate for everyone except admin
    receive() external payable {
        _fallback();
    }

    fallback() external payable {
        _fallback();
    }

    function _fallback() internal {
        if (msg.sender == _getAdmin()) revert ProxyDeniedAdminAccess();
        _delegate(_implementation());
    }

    // --- Internal: delegate helpers
    function _delegate(address impl) internal virtual {
        assembly {
            // Copy msg.data. We take full control of memory in this inline assembly
            calldatacopy(0, 0, calldatasize())
            // Delegatecall to the implementation
            let result := delegatecall(gas(), impl, 0, calldatasize(), 0, 0)
            // Copy returned data
            let size := returndatasize()
            returndatacopy(0, 0, size)
            // Bubble result
            switch result
            case 0 {
                revert(0, size)
            }
            default {
                return(0, size)
            }
        }
    }

    function _delegatecall(address impl, bytes memory data) internal returns (bool ok, bytes memory ret) {
        assembly {
            let freemem := mload(0x40)
            let datalen := mload(data)
            let dataPtr := add(data, 0x20)
            ok := delegatecall(gas(), impl, dataPtr, datalen, 0, 0)
            let size := returndatasize()
            ret := mload(0x40)
            mstore(0x40, add(ret, and(add(add(size, 0x20), 0x1f), not(0x1f))))
            mstore(ret, size)
            returndatacopy(add(ret, 0x20), 0, size)
        }
    }

    // --- Internal: admin and implementation storage
    function _implementation() internal view returns (address impl) {
        bytes32 slot = _IMPLEMENTATION_SLOT;
        assembly {
            impl := sload(slot)
        }
    }

    function _getAdmin() internal view returns (address adm) {
        bytes32 slot = _ADMIN_SLOT;
        assembly {
            adm := sload(slot)
        }
    }

    function _setAdmin(address newAdmin) internal {
        if (newAdmin == address(0)) revert ProxyOnlyAdmin();
        bytes32 slot = _ADMIN_SLOT;
        assembly {
            sstore(slot, newAdmin)
        }
    }

    function _upgradeTo(address newImplementation) internal {
        if (newImplementation.code.length == 0) revert ProxyInvalidImplementation();
        bytes32 slot = _IMPLEMENTATION_SLOT;
        assembly {
            sstore(slot, newImplementation)
        }
        emit Upgraded(newImplementation);
    }

    modifier ifAdmin() {
        if (msg.sender != _getAdmin()) revert ProxyOnlyAdmin();
        _;
    }
}
