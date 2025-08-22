// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Test, console2} from "forge-std/Test.sol";
import {MockDAI} from "../src/MockDAI.sol";

/**
 * @title MockDAI.t.sol
 * @dev Comprehensive tests for MockDAI token
 */
contract MockDAITest is Test {
    MockDAI public mockDAI;
    
    address public owner = address(this);
    address public user1 = address(0x1);
    address public user2 = address(0x2);
    address public lendingContract = address(0x3);
    
    uint256 public constant INITIAL_SUPPLY = 1_000_000 * 10**18;
    
    event LendingContractSet(address indexed oldContract, address indexed newContract);
    event Transfer(address indexed from, address indexed to, uint256 value);
    
    function setUp() public {
        mockDAI = new MockDAI();
    }
    
    // ============ CONSTRUCTOR TESTS ============
    
    function test_Constructor() public {
        assertEq(mockDAI.name(), "Mock DAI");
        assertEq(mockDAI.symbol(), "mDAI");
        assertEq(mockDAI.decimals(), 18);
        assertEq(mockDAI.owner(), owner);
        assertEq(mockDAI.totalSupply(), INITIAL_SUPPLY);
        assertEq(mockDAI.balanceOf(owner), INITIAL_SUPPLY);
    }
    
    // ============ OWNERSHIP TESTS ============
    
    function test_SetLendingContract() public {
        vm.expectEmit(true, true, false, true);
        emit LendingContractSet(address(0), lendingContract);
        
        mockDAI.setLendingContract(lendingContract);
        assertEq(mockDAI.lendingContract(), lendingContract);
    }
    
    function test_SetLendingContract_RevertIfNotOwner() public {
        vm.prank(user1);
        vm.expectRevert();
        mockDAI.setLendingContract(lendingContract);
    }
    
    function test_SetLendingContract_RevertIfZeroAddress() public {
        vm.expectRevert();
        mockDAI.setLendingContract(address(0));
    }
    
    function test_TransferOwnership() public {
        mockDAI.transferOwnership(user1);
        assertEq(mockDAI.owner(), user1);
    }
    
    // ============ MINT TESTS ============
    
    function test_Mint_ByLendingContract() public {
        mockDAI.setLendingContract(lendingContract);
        
        uint256 mintAmount = 1000 * 10**18;
        vm.prank(lendingContract);
        
        vm.expectEmit(true, true, false, true);
        emit Transfer(address(0), user1, mintAmount);
        
        mockDAI.mint(user1, mintAmount);
        
        assertEq(mockDAI.balanceOf(user1), mintAmount);
        assertEq(mockDAI.totalSupply(), INITIAL_SUPPLY + mintAmount);
    }
    
    function test_Mint_RevertIfNotLendingContract() public {
        mockDAI.setLendingContract(lendingContract);
        
        vm.prank(user1);
        vm.expectRevert();
        mockDAI.mint(user2, 1000 * 10**18);
    }
    
    function test_Mint_RevertIfLendingContractNotSet() public {
        vm.prank(lendingContract);
        vm.expectRevert();
        mockDAI.mint(user1, 1000 * 10**18);
    }
    
    // ============ BURN TESTS ============
    
    function test_Burn_ByLendingContract() public {
        mockDAI.setLendingContract(lendingContract);
        
        // First mint some tokens to user1
        vm.prank(lendingContract);
        mockDAI.mint(user1, 1000 * 10**18);
        
        uint256 burnAmount = 500 * 10**18;
        vm.prank(lendingContract);
        
        vm.expectEmit(true, true, false, true);
        emit Transfer(user1, address(0), burnAmount);
        
        mockDAI.burn(user1, burnAmount);
        
        assertEq(mockDAI.balanceOf(user1), 500 * 10**18);
        assertEq(mockDAI.totalSupply(), INITIAL_SUPPLY + 500 * 10**18);
    }
    
    function test_Burn_ByUser() public {
        uint256 burnAmount = 1000 * 10**18;
        
        vm.expectEmit(true, true, false, true);
        emit Transfer(owner, address(0), burnAmount);
        
        mockDAI.burn(burnAmount);
        
        assertEq(mockDAI.balanceOf(owner), INITIAL_SUPPLY - burnAmount);
        assertEq(mockDAI.totalSupply(), INITIAL_SUPPLY - burnAmount);
    }
    
    function test_Burn_RevertIfNotLendingContract() public {
        mockDAI.setLendingContract(lendingContract);
        
        // Mint tokens to user1
        vm.prank(lendingContract);
        mockDAI.mint(user1, 1000 * 10**18);
        
        // Try to burn from user1 without being lending contract
        vm.prank(user2);
        vm.expectRevert();
        mockDAI.burn(user1, 500 * 10**18);
    }
    
    function test_Burn_RevertIfInsufficientBalance() public {
        vm.expectRevert();
        mockDAI.burn(INITIAL_SUPPLY + 1);
    }
    
    // ============ TRANSFER TESTS ============
    
    function test_Transfer() public {
        uint256 transferAmount = 1000 * 10**18;
        
        vm.expectEmit(true, true, false, true);
        emit Transfer(owner, user1, transferAmount);
        
        mockDAI.transfer(user1, transferAmount);
        
        assertEq(mockDAI.balanceOf(owner), INITIAL_SUPPLY - transferAmount);
        assertEq(mockDAI.balanceOf(user1), transferAmount);
    }
    
    function test_Transfer_RevertIfInsufficientBalance() public {
        vm.prank(user1);
        vm.expectRevert();
        mockDAI.transfer(user2, 1000 * 10**18);
    }
    
    // ============ APPROVE TESTS ============
    
    function test_Approve() public {
        uint256 approveAmount = 1000 * 10**18;
        
        mockDAI.approve(user1, approveAmount);
        assertEq(mockDAI.allowance(owner, user1), approveAmount);
    }
    
    function test_TransferFrom() public {
        uint256 approveAmount = 1000 * 10**18;
        uint256 transferAmount = 500 * 10**18;
        
        mockDAI.approve(user1, approveAmount);
        
        vm.prank(user1);
        mockDAI.transferFrom(owner, user2, transferAmount);
        
        assertEq(mockDAI.balanceOf(owner), INITIAL_SUPPLY - transferAmount);
        assertEq(mockDAI.balanceOf(user2), transferAmount);
        assertEq(mockDAI.allowance(owner, user1), approveAmount - transferAmount);
    }
    
    // ============ FUZZ TESTS ============
    
    function testFuzz_MintAndBurn(uint256 amount) public {
        vm.assume(amount > 0 && amount <= type(uint256).max / 2);
        
        mockDAI.setLendingContract(lendingContract);
        
        // Mint
        vm.prank(lendingContract);
        mockDAI.mint(user1, amount);
        assertEq(mockDAI.balanceOf(user1), amount);
        
        // Burn
        vm.prank(lendingContract);
        mockDAI.burn(user1, amount);
        assertEq(mockDAI.balanceOf(user1), 0);
    }
    
    function testFuzz_Transfer(uint256 amount) public {
        vm.assume(amount > 0 && amount <= INITIAL_SUPPLY);
        
        mockDAI.transfer(user1, amount);
        assertEq(mockDAI.balanceOf(user1), amount);
        assertEq(mockDAI.balanceOf(owner), INITIAL_SUPPLY - amount);
    }
}
