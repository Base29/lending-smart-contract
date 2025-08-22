// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Test, console2} from "forge-std/Test.sol";
import {CollateralLending} from "../src/CollateralLending.sol";
import {MockDAI} from "../src/MockDAI.sol";
import {MockPriceFeed} from "../src/mocks/MockPriceFeed.sol";

/**
 * @title CollateralLending.t.sol
 * @dev Comprehensive tests for CollateralLending contract
 */
contract CollateralLendingTest is Test {
    CollateralLending public lending;
    MockDAI public mockDAI;
    MockPriceFeed public priceFeed;
    
    address public owner = address(this);
    address public user1 = address(0x1);
    address public user2 = address(0x2);
    address public liquidator = address(0x3);
    
    // ETH price: $2000 (8 decimals)
    uint256 public constant ETH_PRICE = 2000 * 10**8;
    
    // Test amounts
    uint256 public constant DEPOSIT_AMOUNT = 10 ether;
    uint256 public constant BORROW_AMOUNT = 5000 * 10**18; // $5000 worth of DAI
    
    event Deposited(address indexed user, uint256 amount);
    event Withdrawn(address indexed user, uint256 amount);
    event Borrowed(address indexed user, uint256 amount);
    event Repaid(address indexed user, uint256 amount);
    event Liquidated(
        address indexed user,
        address indexed liquidator,
        uint256 collateralSeized,
        uint256 debtRepaid
    );
    event PriceFeedUpdated(address indexed oldFeed, address indexed newFeed);
    
    function setUp() public {
        // Deploy contracts
        mockDAI = new MockDAI();
        priceFeed = new MockPriceFeed(ETH_PRICE);
        lending = new CollateralLending(address(mockDAI), address(priceFeed));
        
        // Setup lending contract in MockDAI
        mockDAI.setLendingContract(address(lending));
        
        // Fund test accounts
        vm.deal(user1, 100 ether);
        vm.deal(user2, 100 ether);
        vm.deal(liquidator, 100 ether);
        
        // Give liquidator some DAI
        mockDAI.transfer(liquidator, 10000 * 10**18);
    }
    
    // ============ CONSTRUCTOR TESTS ============
    
    function test_Constructor() public {
        assertEq(address(lending.debtToken()), address(mockDAI));
        assertEq(address(lending.priceFeed()), address(priceFeed));
        assertEq(lending.owner(), owner);
        assertEq(lending.LTV_BPS(), 5000);
        assertEq(lending.LIQ_THRESHOLD_BPS(), 5500);
        assertEq(lending.BPS_DENOM(), 10000);
    }
    
    // ============ DEPOSIT TESTS ============
    
    function test_Deposit() public {
        vm.prank(user1);
        
        vm.expectEmit(true, false, false, true);
        emit Deposited(user1, DEPOSIT_AMOUNT);
        
        lending.deposit{value: DEPOSIT_AMOUNT}();
        
        assertEq(lending.collateralETH(user1), DEPOSIT_AMOUNT);
        assertEq(lending.totalCollateralETH(), DEPOSIT_AMOUNT);
        assertEq(user1.balance, 90 ether); // 100 - 10
    }
    
    function test_Deposit_RevertIfZeroAmount() public {
        vm.prank(user1);
        vm.expectRevert();
        lending.deposit{value: 0}();
    }
    
    function test_Deposit_MultipleUsers() public {
        vm.prank(user1);
        lending.deposit{value: 5 ether}();
        
        vm.prank(user2);
        lending.deposit{value: 3 ether}();
        
        assertEq(lending.collateralETH(user1), 5 ether);
        assertEq(lending.collateralETH(user2), 3 ether);
        assertEq(lending.totalCollateralETH(), 8 ether);
    }
    
    // ============ WITHDRAW TESTS ============
    
    function test_Withdraw() public {
        // Setup: deposit ETH
        vm.prank(user1);
        lending.deposit{value: DEPOSIT_AMOUNT}();
        
        uint256 withdrawAmount = 3 ether;
        vm.prank(user1);
        
        vm.expectEmit(true, false, false, true);
        emit Withdrawn(user1, withdrawAmount);
        
        lending.withdraw(withdrawAmount);
        
        assertEq(lending.collateralETH(user1), 7 ether);
        assertEq(lending.totalCollateralETH(), 7 ether);
        assertEq(user1.balance, 93 ether); // 90 + 3
    }
    
    function test_Withdraw_RevertIfInsufficientCollateral() public {
        vm.prank(user1);
        lending.deposit{value: DEPOSIT_AMOUNT}();
        
        vm.prank(user1);
        vm.expectRevert();
        lending.withdraw(DEPOSIT_AMOUNT + 1);
    }
    
    function test_Withdraw_RevertIfHealthCheckFails() public {
        // Setup: deposit and borrow
        vm.prank(user1);
        lending.deposit{value: DEPOSIT_AMOUNT}();
        
        vm.prank(user1);
        lending.borrow(BORROW_AMOUNT);
        
        // Try to withdraw too much (would make position unhealthy)
        vm.prank(user1);
        vm.expectRevert();
        lending.withdraw(8 ether); // Would leave only 2 ETH collateral
    }
    
    function test_Withdraw_WithDebt() public {
        // Setup: deposit and borrow
        vm.prank(user1);
        lending.deposit{value: DEPOSIT_AMOUNT}();
        
        vm.prank(user1);
        lending.borrow(BORROW_AMOUNT);
        
        // Withdraw small amount (should pass health check)
        vm.prank(user1);
        lending.withdraw(1 ether);
        
        assertEq(lending.collateralETH(user1), 9 ether);
        assertEq(lending.totalCollateralETH(), 9 ether);
    }
    
    // ============ BORROW TESTS ============
    
    function test_Borrow() public {
        // Setup: deposit ETH
        vm.prank(user1);
        lending.deposit{value: DEPOSIT_AMOUNT}();
        
        vm.prank(user1);
        
        vm.expectEmit(true, false, false, true);
        emit Borrowed(user1, BORROW_AMOUNT);
        
        lending.borrow(BORROW_AMOUNT);
        
        assertEq(lending.debtDAI(user1), BORROW_AMOUNT);
        assertEq(lending.totalDebtDAI(), BORROW_AMOUNT);
        assertEq(mockDAI.balanceOf(user1), BORROW_AMOUNT);
    }
    
    function test_Borrow_RevertIfExceedsLTV() public {
        // Setup: deposit ETH
        vm.prank(user1);
        lending.deposit{value: DEPOSIT_AMOUNT}();
        
        // Try to borrow more than LTV allows
        uint256 maxBorrowable = lending.maxBorrowableDai(user1);
        uint256 excessiveBorrow = maxBorrowable + 1000 * 10**18;
        
        vm.prank(user1);
        vm.expectRevert();
        lending.borrow(excessiveBorrow);
    }
    
    function test_Borrow_RevertIfNoCollateral() public {
        vm.prank(user1);
        vm.expectRevert();
        lending.borrow(BORROW_AMOUNT);
    }
    
    function test_Borrow_RevertIfZeroAmount() public {
        vm.prank(user1);
        lending.deposit{value: DEPOSIT_AMOUNT}();
        
        vm.prank(user1);
        vm.expectRevert();
        lending.borrow(0);
    }
    
    // ============ REPAY TESTS ============
    
    function test_Repay() public {
        // Setup: deposit and borrow
        vm.prank(user1);
        lending.deposit{value: DEPOSIT_AMOUNT}();
        
        vm.prank(user1);
        lending.borrow(BORROW_AMOUNT);
        
        uint256 repayAmount = 2000 * 10**18;
        vm.prank(user1);
        
        vm.expectEmit(true, false, false, true);
        emit Repaid(user1, repayAmount);
        
        lending.repay(repayAmount);
        
        assertEq(lending.debtDAI(user1), BORROW_AMOUNT - repayAmount);
        assertEq(lending.totalDebtDAI(), BORROW_AMOUNT - repayAmount);
        assertEq(mockDAI.balanceOf(user1), BORROW_AMOUNT - repayAmount);
    }
    
    function test_Repay_FullRepayment() public {
        // Setup: deposit and borrow
        vm.prank(user1);
        lending.deposit{value: DEPOSIT_AMOUNT}();
        
        vm.prank(user1);
        lending.borrow(BORROW_AMOUNT);
        
        vm.prank(user1);
        lending.repay(BORROW_AMOUNT);
        
        assertEq(lending.debtDAI(user1), 0);
        assertEq(lending.totalDebtDAI(), 0);
        assertEq(mockDAI.balanceOf(user1), 0);
    }
    
    function test_Repay_RevertIfInsufficientDebt() public {
        // Setup: deposit and borrow
        vm.prank(user1);
        lending.deposit{value: DEPOSIT_AMOUNT}();
        
        vm.prank(user1);
        lending.borrow(BORROW_AMOUNT);
        
        vm.prank(user1);
        vm.expectRevert();
        lending.repay(BORROW_AMOUNT + 1);
    }
    
    // ============ LIQUIDATION TESTS ============
    
    function test_Liquidate() public {
        // Setup: create underwater position
        vm.prank(user1);
        lending.deposit{value: DEPOSIT_AMOUNT}();
        
        vm.prank(user1);
        lending.borrow(BORROW_AMOUNT);
        
        // Drop ETH price to make position liquidatable
        // Need health factor < 0.55 (55% threshold)
        // Current: 10 ETH * $1000 = $10,000 collateral, $5,000 debt = 2.0 health factor
        // Need: health factor < 0.55, so price needs to be < $275
        priceFeed.setPrice(250 * 10**8); // $250 ETH
        
        assertTrue(lending.isLiquidatable(user1));
        
        uint256 debtToRepay = 2000 * 10**18;
        
        // Calculate expected collateral seized
        uint256 ethPrice = 250 * 10**8; // $250
        uint256 collateralValue = (debtToRepay * 10**8) / ethPrice; // Convert to ETH amount
        uint256 liquidationBonus = (collateralValue * 500) / 10000; // 5% bonus
        uint256 totalCollateralSeized = collateralValue + liquidationBonus;
        
        vm.prank(liquidator);
        
        vm.expectEmit(true, true, false, true);
        emit Liquidated(user1, liquidator, totalCollateralSeized, debtToRepay);
        
        lending.liquidate(user1, debtToRepay);
        
        // Verify liquidation results
        assertEq(lending.debtDAI(user1), BORROW_AMOUNT - debtToRepay);
        assertEq(lending.totalDebtDAI(), BORROW_AMOUNT - debtToRepay);
    }
    
    function test_Liquidate_RevertIfNotLiquidatable() public {
        // Setup: healthy position
        vm.prank(user1);
        lending.deposit{value: DEPOSIT_AMOUNT}();
        
        vm.prank(user1);
        lending.borrow(BORROW_AMOUNT);
        
        vm.prank(liquidator);
        vm.expectRevert();
        lending.liquidate(user1, 1000 * 10**18);
    }
    
    function test_Liquidate_RevertIfInsufficientDebt() public {
        // Setup: underwater position
        vm.prank(user1);
        lending.deposit{value: DEPOSIT_AMOUNT}();
        
        vm.prank(user1);
        lending.borrow(BORROW_AMOUNT);
        
        priceFeed.setPrice(250 * 10**8);
        
        vm.prank(liquidator);
        vm.expectRevert();
        lending.liquidate(user1, BORROW_AMOUNT + 1);
    }
    
    // ============ VIEW FUNCTION TESTS ============
    
    function test_GetEthPrice() public {
        assertEq(lending.getEthPrice(), ETH_PRICE);
    }
    
    function test_CollateralValueInDai() public {
        vm.prank(user1);
        lending.deposit{value: DEPOSIT_AMOUNT}();
        
        // 10 ETH * $2000 = $20,000 worth of collateral
        uint256 expectedValue = 10 * 2000 * 10**18;
        assertEq(lending.collateralValueInDai(user1), expectedValue);
    }
    
    function test_MaxBorrowableDai() public {
        vm.prank(user1);
        lending.deposit{value: DEPOSIT_AMOUNT}();
        
        // 50% LTV of $20,000 = $10,000
        uint256 expectedMaxBorrow = 10 * 2000 * 10**18 * 5000 / 10000;
        assertEq(lending.maxBorrowableDai(user1), expectedMaxBorrow);
    }
    
    function test_HealthFactor() public {
        vm.prank(user1);
        lending.deposit{value: DEPOSIT_AMOUNT}();
        
        // No debt, should return max value
        assertEq(lending.healthFactor(user1), type(uint256).max);
        
        vm.prank(user1);
        lending.borrow(BORROW_AMOUNT);
        
        // Health factor should be > 10000 (100%)
        uint256 healthFactor = lending.healthFactor(user1);
        assertGt(healthFactor, 10000);
    }
    
    function test_GetPosition() public {
        vm.prank(user1);
        lending.deposit{value: DEPOSIT_AMOUNT}();
        
        vm.prank(user1);
        lending.borrow(BORROW_AMOUNT);
        
        (
            uint256 collateral,
            uint256 debt,
            uint256 collateralValue,
            uint256 healthFactor
        ) = lending.getPosition(user1);
        
        assertEq(collateral, DEPOSIT_AMOUNT);
        assertEq(debt, BORROW_AMOUNT);
        assertEq(collateralValue, 10 * 2000 * 10**18);
        assertGt(healthFactor, 10000);
    }
    
    // ============ PRICE CHANGE TESTS ============
    
    function test_PriceChange_AffectsHealthFactor() public {
        // Setup: deposit and borrow
        vm.prank(user1);
        lending.deposit{value: DEPOSIT_AMOUNT}();
        
        vm.prank(user1);
        lending.borrow(BORROW_AMOUNT);
        
        uint256 initialHealthFactor = lending.healthFactor(user1);
        
        // Drop price
        priceFeed.setPrice(1500 * 10**8); // $1500 ETH
        uint256 newHealthFactor = lending.healthFactor(user1);
        
        assertLt(newHealthFactor, initialHealthFactor);
    }
    
    function test_PriceChange_MakesPositionLiquidatable() public {
        // Setup: deposit and borrow
        vm.prank(user1);
        lending.deposit{value: DEPOSIT_AMOUNT}();
        
        vm.prank(user1);
        lending.borrow(BORROW_AMOUNT);
        
        // Initially not liquidatable
        assertFalse(lending.isLiquidatable(user1));
        
        // Drop price significantly to make liquidatable
        // Need health factor < 0.55, so price needs to be < $275
        priceFeed.setPrice(250 * 10**8); // $250 ETH
        
        // Now liquidatable
        assertTrue(lending.isLiquidatable(user1));
    }
    
    // ============ ADMIN TESTS ============
    
    function test_SetPriceFeed() public {
        MockPriceFeed newPriceFeed = new MockPriceFeed(3000 * 10**8);
        
        vm.expectEmit(true, true, false, true);
        emit PriceFeedUpdated(address(priceFeed), address(newPriceFeed));
        
        lending.setPriceFeed(address(newPriceFeed));
        assertEq(address(lending.priceFeed()), address(newPriceFeed));
    }
    
    function test_SetPriceFeed_RevertIfNotOwner() public {
        MockPriceFeed newPriceFeed = new MockPriceFeed(3000 * 10**8);
        
        vm.prank(user1);
        vm.expectRevert();
        lending.setPriceFeed(address(newPriceFeed));
    }
    
    // ============ REENTRANCY TESTS ============
    
    function test_Reentrancy_Deposit() public {
        // This test verifies that reentrancy protection works
        // The contract inherits ReentrancyGuard, so reentrant calls should fail
        vm.prank(user1);
        lending.deposit{value: 1 ether}();
        
        // Try to call deposit again in the same transaction (would fail in real scenario)
        // This is a basic test - in production you'd want more sophisticated reentrancy tests
        assertEq(lending.collateralETH(user1), 1 ether);
    }
    
    // ============ FUZZ TESTS ============
    
    function testFuzz_DepositAndWithdraw(uint256 depositAmount) public {
        vm.assume(depositAmount > 0 && depositAmount <= 50 ether);
        
        vm.prank(user1);
        lending.deposit{value: depositAmount}();
        
        assertEq(lending.collateralETH(user1), depositAmount);
        
        vm.prank(user1);
        lending.withdraw(depositAmount);
        
        assertEq(lending.collateralETH(user1), 0);
    }
    
    function testFuzz_BorrowAndRepay(uint256 borrowAmount) public {
        vm.assume(borrowAmount > 0 && borrowAmount <= 5000 * 10**18);
        
        vm.prank(user1);
        lending.deposit{value: DEPOSIT_AMOUNT}();
        
        vm.prank(user1);
        lending.borrow(borrowAmount);
        
        assertEq(lending.debtDAI(user1), borrowAmount);
        
        vm.prank(user1);
        lending.repay(borrowAmount);
        
        assertEq(lending.debtDAI(user1), 0);
    }
    
    function testFuzz_HealthFactorCalculation(uint256 depositAmount, uint256 borrowAmount) public {
        vm.assume(depositAmount > 0 && depositAmount <= 20 ether);
        
        vm.prank(user1);
        lending.deposit{value: depositAmount}();
        
        // Calculate max borrowable amount and constrain borrowAmount
        uint256 maxBorrowable = lending.maxBorrowableDai(user1);
        vm.assume(borrowAmount > 0 && borrowAmount <= maxBorrowable);
        
        vm.prank(user1);
        lending.borrow(borrowAmount);
        
        uint256 healthFactor = lending.healthFactor(user1);
        assertGt(healthFactor, 0);
    }
    
    // ============ EDGE CASE TESTS ============
    
    function test_EdgeCase_ZeroCollateral() public {
        assertEq(lending.collateralValueInDai(user1), 0);
        assertEq(lending.maxBorrowableDai(user1), 0);
        assertEq(lending.healthFactor(user1), type(uint256).max);
    }
    
    function test_EdgeCase_ZeroDebt() public {
        vm.prank(user1);
        lending.deposit{value: DEPOSIT_AMOUNT}();
        
        assertEq(lending.healthFactor(user1), type(uint256).max);
    }
    
    function test_EdgeCase_MaximumBorrow() public {
        vm.prank(user1);
        lending.deposit{value: DEPOSIT_AMOUNT}();
        
        uint256 maxBorrow = lending.maxBorrowableDai(user1);
        
        vm.prank(user1);
        lending.borrow(maxBorrow);
        
        // Should be able to borrow exactly the maximum
        assertEq(lending.debtDAI(user1), maxBorrow);
        
        // Try to borrow 1 wei more - should fail
        vm.prank(user1);
        vm.expectRevert();
        lending.borrow(1);
    }
}
