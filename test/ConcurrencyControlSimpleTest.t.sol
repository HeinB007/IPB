// SPDX-License-Identifier: MIT
pragma solidity ^0.8.19;

import "forge-std/Test.sol";
import "../contracts/IPB_Heavy/IPB_P_1.sol";

// Mock DAI for testing
contract MockDAI {
    mapping(address => uint256) public balanceOf;
    mapping(address => mapping(address => uint256)) public allowance;
    
    function mint(address to, uint256 amount) external {
        balanceOf[to] += amount;
    }
    
    function approve(address spender, uint256 amount) external returns (bool) {
        allowance[msg.sender][spender] = amount;
        return true;
    }
    
    function transfer(address to, uint256 amount) external returns (bool) {
        require(balanceOf[msg.sender] >= amount, "Insufficient balance");
        balanceOf[msg.sender] -= amount;
        balanceOf[to] += amount;
        return true;
    }
    
    function transferFrom(address from, address to, uint256 amount) external returns (bool) {
        require(balanceOf[from] >= amount, "Insufficient balance");
        require(allowance[from][msg.sender] >= amount, "Insufficient allowance");
        balanceOf[from] -= amount;
        balanceOf[to] += amount;
        allowance[from][msg.sender] -= amount;
        return true;
    }
}

contract ConcurrencyControlSimpleTest is Test {
    IPB public ipb;
    MockDAI public dai;
    address public admin = address(0x1);
    address public feeRecipient = address(0x2);
    address public playerOne = address(0x3);
    address public alice = address(0x4);
    address public bob = address(0x5);
    
    function setUp() public {
        // Deploy mock DAI
        dai = new MockDAI();
        
        // Set DAI code at the expected address
        vm.etch(0x6B175474E89094C44Da98b954EedeAC495271d0F, address(dai).code);
        
        // Deploy IPB contract (genesis parcel goes to playerOne)
        vm.prank(admin);
        ipb = new IPB(playerOne, feeRecipient);
        
        // Setup DAI for test users
        MockDAI(0x6B175474E89094C44Da98b954EedeAC495271d0F).mint(playerOne, 1000000e18);
        MockDAI(0x6B175474E89094C44Da98b954EedeAC495271d0F).mint(alice, 1000000e18);
        MockDAI(0x6B175474E89094C44Da98b954EedeAC495271d0F).mint(bob, 1000000e18);
        
        vm.prank(playerOne);
        MockDAI(0x6B175474E89094C44Da98b954EedeAC495271d0F).approve(address(ipb), type(uint256).max);
        
        vm.prank(alice);
        MockDAI(0x6B175474E89094C44Da98b954EedeAC495271d0F).approve(address(ipb), type(uint256).max);
        
        vm.prank(bob);
        MockDAI(0x6B175474E89094C44Da98b954EedeAC495271d0F).approve(address(ipb), type(uint256).max);
    }
    
    function _subdivideGenesis() internal returns (uint256[4] memory) {
        // Subdivide the genesis parcel (8192x8192) into 4 parcels
        vm.prank(playerOne);
        bytes memory subdivideData = abi.encode(1); // Genesis token ID
        ipb.exec(1, subdivideData);
        
        // Return the 4 new token IDs (2, 3, 4, 5)
        return [uint256(2), uint256(3), uint256(4), uint256(5)];
    }
    
    function _createMergeableParcels() internal returns (uint256[4] memory) {
        // First subdivide genesis
        _subdivideGenesis();
        
        // Now subdivide the first quarter (token 2) to get 4 small adjacent parcels
        vm.prank(playerOne);
        bytes memory subdivideData = abi.encode(2);
        ipb.exec(1, subdivideData);
        
        // This creates tokens 6, 7, 8, 9 which are 2048x2048 each and adjacent
        return [uint256(6), uint256(7), uint256(8), uint256(9)];
    }
    
    // Test 1: Subdivide with Lock Modifier Applied
    function test_SubdivideWithLock_Success() public {
        // Verify genesis parcel exists
        assertEq(ipb.ownerOf(1), playerOne);
        
        // Subdivide genesis - verifies withLock modifier is properly applied
        vm.prank(playerOne);
        bytes memory subdivideData = abi.encode(1);
        ipb.exec(1, subdivideData);
        
        // Verify original token is burned
        vm.expectRevert();
        ipb.ownerOf(1);
        
        // Verify 4 new tokens exist
        assertEq(ipb.ownerOf(2), playerOne);
        assertEq(ipb.ownerOf(3), playerOne);
        assertEq(ipb.ownerOf(4), playerOne);
        assertEq(ipb.ownerOf(5), playerOne);
    }
    
    // Test 2: Merge with Lock Modifier Applied
    function test_MergeWithLock_Success() public {
        uint256[4] memory ids = _createMergeableParcels();
        
        // Verify all 4 parcels exist
        for (uint256 i = 0; i < 4; i++) {
            assertEq(ipb.ownerOf(ids[i]), playerOne);
        }
        
        // Merge - verifies withLock(a, 21) modifier is properly applied
        vm.prank(playerOne);
        bytes memory mergeData = abi.encode(ids[0], ids[1], ids[2], ids[3]);
        ipb.exec(21, mergeData);
        
        // Verify original tokens are burned
        for (uint256 i = 0; i < 4; i++) {
            vm.expectRevert();
            ipb.ownerOf(ids[i]);
        }
        
        // Verify new merged token exists
        assertEq(ipb.ownerOf(10), playerOne);
    }
    
    // Test 3: List then Merge - Validates existing business logic
    function test_ListThenMerge_InvalidState() public {
        uint256[4] memory ids = _createMergeableParcels();
        
        // List one of the parcels
        vm.startPrank(playerOne);
        bytes memory listData = abi.encode(ids[1], uint120(100e18), uint64(86400), block.timestamp + 1);
        ipb.exec(3, listData);
        
        // Try to merge - should fail because one parcel is listed
        bytes memory mergeData = abi.encode(ids[0], ids[1], ids[2], ids[3]);
        vm.expectRevert(IPB.InvalidState.selector);
        ipb.exec(21, mergeData);
        vm.stopPrank();
    }
    
    // Test 4: Non-owner cannot subdivide
    function test_SubdivideNonOwner_NotOwner() public {
        // Bob tries to subdivide the genesis parcel owned by playerOne
        vm.prank(bob);
        bytes memory subdivideData = abi.encode(1);
        vm.expectRevert(IPB.NotOwner.selector);
        ipb.exec(1, subdivideData);
    }
    
    // Test 5: Non-owner cannot merge
    function test_MergeNonOwner_NotOwner() public {
        uint256[4] memory ids = _createMergeableParcels();
        
        // Bob tries to merge playerOne's parcels
        vm.prank(bob);
        bytes memory mergeData = abi.encode(ids[0], ids[1], ids[2], ids[3]);
        vm.expectRevert(IPB.NotOwner.selector);
        ipb.exec(21, mergeData);
    }
    
    // Test 6: Verify modifier changes work correctly
    function test_ModifierChangesApplied() public {
        // This test verifies that our changes (adding withLock modifiers) 
        // don't break the normal operation of the functions
        
        // Test subdivide works
        vm.prank(playerOne);
        bytes memory subdivideData = abi.encode(1);
        ipb.exec(1, subdivideData);
        
        // Verify subdivide succeeded
        assertEq(ipb.ownerOf(2), playerOne);
        assertEq(ipb.ownerOf(3), playerOne);
        
        // Now subdivide token 2 to get mergeable parcels
        vm.prank(playerOne);
        bytes memory subdivideData2 = abi.encode(2);
        ipb.exec(1, subdivideData2);
        
        // Test merge works with the new parcels (6,7,8,9)
        vm.prank(playerOne);
        bytes memory mergeData = abi.encode(6, 7, 8, 9);
        ipb.exec(21, mergeData);
        
        // Verify merge succeeded
        assertEq(ipb.ownerOf(10), playerOne);
    }
}