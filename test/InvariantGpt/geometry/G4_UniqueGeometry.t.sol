// SPDX-License-Identifier: MIT
pragma solidity 0.8.28;

import "forge-std/Test.sol";
import "../Handler.sol";

/**
 * @title G4_UniqueGeometry - Invariant G4: Uniqueness of Geometry Among Active Tokens
 * @notice Ensures that no two active tokens share the same (x1,y1,x2,y2) coordinates
 * @dev Uses hash-based uniqueness checking for efficient O(n) verification
 */
contract G4_UniqueGeometry is Test {
    Handler public handler;
    IPB public ipb;

    // ACTIVE states
    uint8 public constant ACTIVE_AVAILABLE = 1;
    uint8 public constant ACTIVE_LISTED = 2;
    uint8 public constant ACTIVE_RENTED = 3;

    struct GeometryRecord {
        uint256 tokenId;
        uint32 x1;
        uint32 y1;
        uint32 x2;
        uint32 y2;
        bytes32 geometryHash;
    }

    address public alice;
    address public feeRecipient;

    function setUp() public {
        alice = tx.origin;
        feeRecipient = makeAddr("feeRecipient");
        ipb = new IPB(alice, feeRecipient);
        handler = new Handler(ipb);
        targetContract(address(handler));
    }

    /**
     * @notice Invariant G4: Uniqueness of Geometry Among Active Tokens
     * @dev Checks that no two active tokens have identical coordinates
     */
    function invariant_uniqueGeometry() public view {
        GeometryRecord[] memory geometries = getActiveGeometries();

        // Check for duplicate geometries using hash comparison
        for (uint256 i = 0; i < geometries.length; i++) {
            for (uint256 j = i + 1; j < geometries.length; j++) {
                bytes32 hash1 = geometries[i].geometryHash;
                bytes32 hash2 = geometries[j].geometryHash;

                assertFalse(
                    hash1 == hash2,
                    string(abi.encodePacked(
                        "G4 violated: Tokens ", vm.toString(geometries[i].tokenId),
                        " and ", vm.toString(geometries[j].tokenId),
                        " have identical geometry: (",
                        vm.toString(geometries[i].x1), ",", vm.toString(geometries[i].y1), ",",
                        vm.toString(geometries[i].x2), ",", vm.toString(geometries[i].y2), ")"
                    ))
                );
            }
        }
    }

    /**
     * @notice Get all active geometries with their hashes
     * @return geometries Array of geometry records for active parcels
     */
    function getActiveGeometries() public view returns (GeometryRecord[] memory geometries) {
        uint256[] memory activeTokens = handler.getActiveTokenIds();

        // First pass: count valid geometries
        uint256 validCount = 0;
        for (uint256 i = 0; i < activeTokens.length; i++) {
            if (isParcelActiveWithGeometry(activeTokens[i])) {
                validCount++;
            }
        }

        // Second pass: collect geometries
        geometries = new GeometryRecord[](validCount);
        uint256 index = 0;

        for (uint256 i = 0; i < activeTokens.length && index < validCount; i++) {
            uint256 tokenId = activeTokens[i];

            try ipb.getParcel(tokenId) returns (
                address owner,
                uint32 x1, uint32 y1, uint32 x2, uint32 y2,
                uint8 state, address, uint64, uint64, uint120, uint64,
                string memory, string memory, string memory, string memory
            ) {
                if (owner != address(0) && (state == ACTIVE_AVAILABLE || state == ACTIVE_LISTED || state == ACTIVE_RENTED)) {
                    bytes32 geometryHash = keccak256(abi.encode(x1, y1, x2, y2));

                    geometries[index] = GeometryRecord({
                        tokenId: tokenId,
                        x1: x1,
                        y1: y1,
                        x2: x2,
                        y2: y2,
                        geometryHash: geometryHash
                    });
                    index++;
                }
            } catch {
                continue;
            }
        }

        // Resize if needed
        if (index < validCount) {
            GeometryRecord[] memory resizedArray = new GeometryRecord[](index);
            for (uint256 i = 0; i < index; i++) {
                resizedArray[i] = geometries[i];
            }
            return resizedArray;
        }
    }

    /**
     * @notice Check if a parcel is active and has geometry
     * @param tokenId The token ID to check
     * @return valid Whether the parcel is active with geometry
     */
    function isParcelActiveWithGeometry(uint256 tokenId) public view returns (bool valid) {
        try ipb.getParcel(tokenId) returns (
            address owner, uint32, uint32, uint32, uint32,
            uint8 state, address, uint64, uint64, uint120, uint64,
            string memory, string memory, string memory, string memory
        ) {
            return owner != address(0) && (state == ACTIVE_AVAILABLE || state == ACTIVE_LISTED || state == ACTIVE_RENTED);
        } catch {
            return false;
        }
    }

    /**
     * @notice Get geometry hash for a specific token
     * @param tokenId The token ID to get hash for
     * @return geometryHash The hash of the token's geometry
     */
    function getGeometryHash(uint256 tokenId) external view returns (bytes32 geometryHash) {
        try ipb.getParcel(tokenId) returns (
            address owner,
            uint32 x1, uint32 y1, uint32 x2, uint32 y2,
            uint8 state, address, uint64, uint64, uint120, uint64,
            string memory, string memory, string memory, string memory
        ) {
            if (owner != address(0) && (state == ACTIVE_AVAILABLE || state == ACTIVE_LISTED || state == ACTIVE_RENTED)) {
                return keccak256(abi.encode(x1, y1, x2, y2));
            }
        } catch {
            // Return zero hash for invalid tokens
        }
        return bytes32(0);
    }

    /**
     * @notice Check if two tokens have identical geometry
     * @param tokenId1 First token ID
     * @param tokenId2 Second token ID
     * @return identical Whether the tokens have identical geometry
     */
    function hasIdenticalGeometry(uint256 tokenId1, uint256 tokenId2) external view returns (bool identical) {
        if (tokenId1 == tokenId2) return false;

        bytes32 hash1 = this.getGeometryHash(tokenId1);
        bytes32 hash2 = this.getGeometryHash(tokenId2);

        return (hash1 != bytes32(0)) && (hash2 != bytes32(0)) && (hash1 == hash2);
    }

    /**
     * @notice Get geometry uniqueness statistics
     * @return activeCount Number of active parcels
     * @return uniqueCount Number of unique geometries
     * @return duplicateCount Number of duplicate geometries found
     */
    function getGeometryStatistics() external view returns (
        uint256 activeCount,
        uint256 uniqueCount,
        uint256 duplicateCount
    ) {
        GeometryRecord[] memory geometries = getActiveGeometries();
        activeCount = geometries.length;

        // Use a simple approach to count unique geometries
        bool[] memory counted = new bool[](geometries.length);

        for (uint256 i = 0; i < geometries.length; i++) {
            if (counted[i]) continue;

            uniqueCount++;
            uint256 duplicatesForThisGeometry = 0;

            for (uint256 j = i + 1; j < geometries.length; j++) {
                if (geometries[i].geometryHash == geometries[j].geometryHash) {
                    counted[j] = true;
                    duplicatesForThisGeometry++;
                }
            }

            if (duplicatesForThisGeometry > 0) {
                duplicateCount += duplicatesForThisGeometry;
            }
        }
    }

    /**
     * @notice Find all duplicate geometry groups
     * @return duplicateGroups Array of arrays containing token IDs with identical geometries
     */
    function findDuplicateGeometries() external view returns (uint256[][] memory duplicateGroups) {
        GeometryRecord[] memory geometries = getActiveGeometries();

        // First pass: count duplicate groups
        bool[] memory processed = new bool[](geometries.length);
        uint256 groupCount = 0;

        for (uint256 i = 0; i < geometries.length; i++) {
            if (processed[i]) continue;

            uint256 groupSize = 1;
            for (uint256 j = i + 1; j < geometries.length; j++) {
                if (geometries[i].geometryHash == geometries[j].geometryHash) {
                    groupSize++;
                }
            }

            if (groupSize > 1) {
                groupCount++;
            }

            processed[i] = true;
            for (uint256 j = i + 1; j < geometries.length; j++) {
                if (geometries[i].geometryHash == geometries[j].geometryHash) {
                    processed[j] = true;
                }
            }
        }

        // Second pass: collect duplicate groups
        duplicateGroups = new uint256[][](groupCount);
        processed = new bool[](geometries.length);
        uint256 groupIndex = 0;

        for (uint256 i = 0; i < geometries.length; i++) {
            if (processed[i]) continue;

            uint256 groupSize = 1;
            for (uint256 j = i + 1; j < geometries.length; j++) {
                if (geometries[i].geometryHash == geometries[j].geometryHash) {
                    groupSize++;
                }
            }

            if (groupSize > 1) {
                duplicateGroups[groupIndex] = new uint256[](groupSize);
                duplicateGroups[groupIndex][0] = geometries[i].tokenId;
                uint256 tokenIndex = 1;

                for (uint256 j = i + 1; j < geometries.length; j++) {
                    if (geometries[i].geometryHash == geometries[j].geometryHash) {
                        duplicateGroups[groupIndex][tokenIndex] = geometries[j].tokenId;
                        tokenIndex++;
                        processed[j] = true;
                    }
                }
                groupIndex++;
            }

            processed[i] = true;
        }
    }

    /**
     * @notice Manual test for geometry uniqueness after subdivision
     */
    function test_uniqueGeometryAfterSubdivision() public {
        // Subdivide genesis token
        uint256 fee = ipb.subdivideFeeNative();

        vm.startPrank(tx.origin, tx.origin);
        vm.deal(tx.origin, fee);
        ipb.exec{value: fee}(1, abi.encode(1));

        // Check all children have unique geometries
        for (uint256 i = 2; i <= 5; i++) {
            for (uint256 j = i + 1; j <= 5; j++) {
                assertFalse(
                    this.hasIdenticalGeometry(i, j),
                    "Child parcels should have unique geometries"
                );
            }
        }

        // Get statistics
        (uint256 activeCount, uint256 uniqueCount, uint256 duplicateCount) = this.getGeometryStatistics();

        assertEq(activeCount, 4, "Should have 4 active parcels after subdivision");
        assertEq(uniqueCount, 4, "Should have 4 unique geometries");
        assertEq(duplicateCount, 0, "Should have no duplicate geometries");
    }

    /**
     * @notice Manual test for geometry uniqueness after merge
     */
    function test_uniqueGeometryAfterMerge() public {
        // First subdivide to create children
        uint256 fee = ipb.subdivideFeeNative();

        vm.startPrank(tx.origin, tx.origin);
        vm.deal(tx.origin, fee);
        ipb.exec{value: fee}(1, abi.encode(1));

        // Then merge them back
        uint256 mergeFee = ipb.mergeFeeNative();
        vm.startPrank(tx.origin, tx.origin);
        vm.deal(tx.origin, mergeFee);
        ipb.exec{value: mergeFee}(21, abi.encode(2, 3, 4, 5));

        // Check only one geometry exists (the merged parcel)
        (uint256 activeCount, uint256 uniqueCount, uint256 duplicateCount) = this.getGeometryStatistics();

        assertEq(activeCount, 1, "Should have 1 active parcel after merge");
        assertEq(uniqueCount, 1, "Should have 1 unique geometry");
        assertEq(duplicateCount, 0, "Should have no duplicate geometries");
    }

    /**
     * @notice Manual test for geometry uniqueness with multiple subdivisions
     */
    function test_uniqueGeometryAfterMultipleSubdivisions() public {
        uint256 fee = ipb.subdivideFeeNative();

        // Multiple subdivisions
        vm.startPrank(tx.origin, tx.origin);
        vm.deal(tx.origin, fee);
        ipb.exec{value: fee}(1, abi.encode(1)); // Subdivide genesis

        vm.startPrank(tx.origin, tx.origin);
        vm.deal(tx.origin, fee);
        ipb.exec{value: fee}(1, abi.encode(2)); // Subdivide first child

        // Check all active parcels have unique geometries
        uint256[][] memory duplicates = this.findDuplicateGeometries();
        assertEq(duplicates.length, 0, "Should have no duplicate geometries");

        // Verify statistics
        (uint256 activeCount, uint256 uniqueCount, uint256 duplicateCount) = this.getGeometryStatistics();

        assertGt(activeCount, 1, "Should have multiple active parcels");
        assertEq(uniqueCount, activeCount, "Unique count should equal active count");
        assertEq(duplicateCount, 0, "Should have no duplicates");
    }

    /**
     * @notice Test edge cases for geometry hashing
     */
    function test_geometryHashingEdgeCases() public {
        // Test with non-existent token
        bytes32 hash = this.getGeometryHash(999999);
        assertEq(hash, bytes32(0), "Non-existent token should have zero hash");

        // Test with genesis token
        bytes32 genesisHash = this.getGeometryHash(1);
        assertTrue(genesisHash != bytes32(0), "Genesis token should have non-zero hash");

        // Test identical geometry check with same token
        assertFalse(this.hasIdenticalGeometry(1, 1), "Same token should not be considered identical geometry");

        // Test with non-existent tokens
        assertFalse(this.hasIdenticalGeometry(999998, 999999), "Non-existent tokens should not be considered identical");
    }
}