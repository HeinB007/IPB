// SPDX-License-Identifier: MIT
pragma solidity ^0.8.19;

import {Test} from "forge-std/Test.sol";
import {IPB} from "../../contracts/IPB_Heavy/IPBMax.sol";
import {MockPOL} from "./mocks/MockPOL.sol";

contract BaseLocalPOLTest is Test {
    IPB public ipb;
    MockPOL public mockPol;

    address public constant POL_ADDRESS = 0x0000000000000000000000000000000000001010;

    address public admin = makeAddr("admin");
    address public seller = makeAddr("seller");
    address public buyer1 = makeAddr("buyer1");
    address public buyer2 = makeAddr("buyer2");
    address public feeRecipient = makeAddr("feeRecipient");

    uint256 constant STARTING_BALANCE = 1_000 * 1e18;

    function setUp() public virtual {
        // 1. Deploy the MockPOL contract
        mockPol = new MockPOL();

        // 2. Use cheatcode to place the mock's bytecode at the official POL address
        vm.etch(POL_ADDRESS, address(mockPol).code);

        // 3. Deploy the IPB contract (it will now interact with our mock at POL_ADDRESS)
        vm.prank(admin);
        ipb = new IPB(seller, feeRecipient);

        // 4. Mint mock POL tokens to test accounts
        mockPol.mint(seller, STARTING_BALANCE);
        mockPol.mint(buyer1, STARTING_BALANCE);
        mockPol.mint(buyer2, STARTING_BALANCE);

        // 5. Approve IPB contract to spend POL for each account
        vm.prank(seller);
        mockPol.approve(address(ipb), type(uint256).max);
        vm.prank(buyer1);
        mockPol.approve(address(ipb), type(uint256).max);
        vm.prank(buyer2);
        mockPol.approve(address(ipb), type(uint256).max);

        // 6. Set fees for testing (using vm.store to set storage slots)
        // Set subdivideFeePOL to 10e18
        vm.store(address(ipb), bytes32(uint256(7)), bytes32(uint256(10e18)));
        // Set mergeFeePOL to 10e18
        vm.store(address(ipb), bytes32(uint256(6)), bytes32(uint256(10e18)));
        // Set saleFeeBps to 500 (5%)
        vm.store(address(ipb), bytes32(uint256(3)), bytes32(uint256(500)));
        // Set rentFeeBps to 500 (5%)
        vm.store(address(ipb), bytes32(uint256(4)), bytes32(uint256(500)));
        // Set offerFeeBps to 500 (5%)
        vm.store(address(ipb), bytes32(uint256(5)), bytes32(uint256(500)));
        // minFeePOL is already set to 20e18 in constructor
    }
}