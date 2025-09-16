// SPDX-License-Identifier: MIT
pragma solidity 0.8.28;

import "forge-std/Test.sol";
import "../../contracts/IPB_Heavy/IPB_P_1.sol";

/**
 * @title IPBEscrowRefactorTest
 * @notice Unit tests to verify the escrow accounting refactor maintains correct behavior
 */
contract IPBEscrowRefactorTest is Test {
    IPB public ipb;
    address public constant DAI = 0x6B175474E89094C44Da98b954EedeAC495271d0F;
    
    address public alice = makeAddr("alice");
    address public bob = makeAddr("bob");
    address public charlie = makeAddr("charlie");
    address public feeRecipient = makeAddr("feeRecipient");
    
    uint256 public constant GENESIS_TOKEN_ID = 1;
    
    function setUp() public {
        // Deploy IPB contract
        ipb = new IPB(alice, feeRecipient);
        
        // Mock DAI for testing (without forking)
        vm.etch(DAI, address(new MockDAI()).code);
        
        // Setup test actors with DAI
        MockDAI(DAI).mint(alice, 1_000_000e18);
        MockDAI(DAI).mint(bob, 1_000_000e18);
        MockDAI(DAI).mint(charlie, 1_000_000e18);
        
        vm.prank(alice);
        MockDAI(DAI).approve(address(ipb), type(uint256).max);
        
        vm.prank(bob);
        MockDAI(DAI).approve(address(ipb), type(uint256).max);
        
        vm.prank(charlie);
        MockDAI(DAI).approve(address(ipb), type(uint256).max);
    }
    
    /**
     * @notice Test that _releaseEscrowToCredits correctly updates credits when canceling an offer
     */
    function test_cancelOffer_usesReleaseEscrowToCredits() public {
        // Bob makes an offer on the genesis parcel
        uint128 offerAmount = 100e18;
        vm.prank(bob);
        ipb.exec(6, abi.encode(GENESIS_TOKEN_ID, offerAmount, uint64(block.timestamp + 1 hours), block.timestamp + 1));
        
        // Verify offer was created
        (address buyer, uint128 amount,) = ipb.offers(GENESIS_TOKEN_ID);
        assertEq(buyer, bob);
        assertEq(amount, offerAmount);
        
        // Bob cancels his offer
        vm.prank(bob);
        ipb.exec(7, abi.encode(GENESIS_TOKEN_ID));
        
        // Verify credits were updated via _releaseEscrowToCredits
        assertEq(ipb.credits(bob), offerAmount);
        
        // Verify offer was cleared
        (buyer, amount,) = ipb.offers(GENESIS_TOKEN_ID);
        assertEq(buyer, address(0));
        assertEq(amount, 0);
    }
    
    /**
     * @notice Test that outbidding an offer uses _releaseEscrowToCredits for the previous bidder
     */
    function test_makeOffer_outbid_usesReleaseEscrowToCredits() public {
        // Bob makes initial offer
        uint128 initialOffer = 100e18;
        vm.prank(bob);
        ipb.exec(6, abi.encode(GENESIS_TOKEN_ID, initialOffer, uint64(block.timestamp + 1 hours), block.timestamp + 1));
        
        // Charlie outbids with 10% more
        uint128 outbidAmount = 111e18;
        vm.prank(charlie);
        ipb.exec(6, abi.encode(GENESIS_TOKEN_ID, outbidAmount, uint64(block.timestamp + 1 hours), block.timestamp + 1));
        
        // Verify Bob's funds were released to credits via _releaseEscrowToCredits
        assertEq(ipb.credits(bob), initialOffer);
        
        // Verify Charlie's offer is now active
        (address buyer, uint128 amount,) = ipb.offers(GENESIS_TOKEN_ID);
        assertEq(buyer, charlie);
        assertEq(amount, outbidAmount);
    }
    
    /**
     * @notice Test that canceling a rent proposal uses _releaseEscrowToCredits
     */
    function test_cancelRentProposal_usesReleaseEscrowToCredits() public {
        // Bob proposes rent
        uint128 dailyRate = 10e18;
        uint64 daysCount = 7;
        vm.prank(bob);
        ipb.exec(9, abi.encode(GENESIS_TOKEN_ID, dailyRate, daysCount, uint64(block.timestamp + 1 hours), block.timestamp + 1));
        
        // Verify proposal was created  
        (address proposer, uint128 totalAmount, uint128 storedDailyRate, uint64 storedDaysCount,) = ipb.rentProposals(GENESIS_TOKEN_ID);
        assertEq(proposer, bob);
        assertEq(totalAmount, dailyRate * daysCount);
        assertEq(storedDailyRate, dailyRate);
        assertEq(storedDaysCount, daysCount);
        
        // Bob cancels his rent proposal
        vm.prank(bob);
        ipb.exec(10, abi.encode(GENESIS_TOKEN_ID));
        
        // Verify credits were updated via _releaseEscrowToCredits
        assertEq(ipb.credits(bob), dailyRate * daysCount);
        
        // Verify proposal was cleared
        (proposer, totalAmount,,,) = ipb.rentProposals(GENESIS_TOKEN_ID);
        assertEq(proposer, address(0));
        assertEq(totalAmount, 0);
    }
    
    /**
     * @notice Test that outbidding a rent proposal uses _releaseEscrowToCredits
     */
    function test_proposeRent_outbid_usesReleaseEscrowToCredits() public {
        // Bob makes initial rent proposal
        uint128 dailyRate = 10e18;
        uint64 daysCount = 7;
        vm.prank(bob);
        ipb.exec(9, abi.encode(GENESIS_TOKEN_ID, dailyRate, daysCount, uint64(block.timestamp + 1 hours), block.timestamp + 1));
        
        // Charlie outbids with 10% more
        uint128 higherDailyRate = 11e18;
        vm.prank(charlie);
        ipb.exec(9, abi.encode(GENESIS_TOKEN_ID, higherDailyRate, daysCount, uint64(block.timestamp + 1 hours), block.timestamp + 1));
        
        // Verify Bob's funds were released to credits via _releaseEscrowToCredits
        assertEq(ipb.credits(bob), dailyRate * daysCount);
        
        // Verify Charlie's proposal is now active
        (address proposer, uint128 totalAmount,,,) = ipb.rentProposals(GENESIS_TOKEN_ID);
        assertEq(proposer, charlie);
        assertEq(totalAmount, higherDailyRate * daysCount);
    }
    
    /**
     * @notice Test that accepting an offer clears losing rent proposals via _releaseEscrowToCredits
     */
    function test_acceptOffer_clearsRentProposal_usesReleaseEscrowToCredits() public {
        // Charlie proposes rent
        uint128 dailyRate = 10e18;
        uint64 daysCount = 7;
        vm.prank(charlie);
        ipb.exec(9, abi.encode(GENESIS_TOKEN_ID, dailyRate, daysCount, uint64(block.timestamp + 1 hours), block.timestamp + 1));
        
        // Bob makes an offer
        uint128 offerAmount = 500e18;
        vm.prank(bob);
        ipb.exec(6, abi.encode(GENESIS_TOKEN_ID, offerAmount, uint64(block.timestamp + 1 hours), block.timestamp + 1));
        
        // Alice (owner) accepts Bob's offer
        vm.prank(alice);
        ipb.exec(8, abi.encode(GENESIS_TOKEN_ID, block.timestamp + 1));
        
        // Verify Charlie's rent proposal was refunded to credits via _releaseEscrowToCredits
        assertEq(ipb.credits(charlie), dailyRate * daysCount);
        
        // Verify ownership changed to Bob
        assertEq(ipb.ownerOf(GENESIS_TOKEN_ID), bob);
    }
}

/**
 * @title MockDAI
 * @notice Simple mock DAI token for testing without forking
 */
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