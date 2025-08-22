// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Script, console2} from "forge-std/Script.sol";
import {CollateralLending} from "../src/CollateralLending.sol";
import {MockDAI} from "../src/MockDAI.sol";
import {MockPriceFeed} from "../src/mocks/MockPriceFeed.sol";

/**
 * @title TestLocal.s.sol
 * @dev Local testing script for the lending protocol
 * @dev Run with: forge script script/TestLocal.s.sol --rpc-url http://localhost:8545 --broadcast
 */
contract TestLocalScript is Script {
    CollateralLending public lending;
    MockDAI public mockDAI;
    MockPriceFeed public priceFeed;
    
    address public user1 = address(0x70997970C51812dc3A010C7d01b50e0d17dc79C8);
    address public user2 = address(0x3C44CdDdB6a900fa2b585dd299e03d12FA4293BC);
    
    // Private keys from Anvil
    uint256 public user1PrivateKey = 0x59c6995e998f97a5a0044966f0945389dc9e86dae88c7a8412f4603b6b78690d;
    uint256 public user2PrivateKey = 0x5de4111afa1a4b94908f83103eb1f1706367c2e68ca870fc3fb9a804cdab365a;
    
    function run() external {
        uint256 deployerPrivateKey = vm.envUint("PRIVATE_KEY");
        
        console2.log("=== LOCAL TESTING SCRIPT ===");
        console2.log("User1:", user1);
        console2.log("User2:", user2);
        
        // Deploy contracts first
        console2.log("Deploying contracts...");
        
        vm.startBroadcast(deployerPrivateKey);
        
        mockDAI = new MockDAI();
        priceFeed = new MockPriceFeed(2000 * 10**8); // $2000 ETH
        lending = new CollateralLending(address(mockDAI), address(priceFeed));
        
        // Setup MockDAI
        mockDAI.setLendingContract(address(lending));
        
        console2.log("MockDAI deployed at:", address(mockDAI));
        console2.log("PriceFeed deployed at:", address(priceFeed));
        console2.log("Lending deployed at:", address(lending));
        
        vm.stopBroadcast();
        
        // Test 1: User1 deposits ETH
        console2.log("\n=== TEST 1: User1 Deposits ETH ===");
        
        vm.startBroadcast(user1PrivateKey);
        lending.deposit{value: 10 ether}();
        vm.stopBroadcast();
        
        console2.log("User1 deposited 10 ETH");
        console2.log("User1 collateral:", lending.collateralETH(user1) / 1e18, "ETH");
        console2.log("Total collateral:", lending.totalCollateralETH() / 1e18, "ETH");
        
        // Test 2: Check max borrowable
        console2.log("\n=== TEST 2: Check Max Borrowable ===");
        uint256 maxBorrow = lending.maxBorrowableDai(user1);
        console2.log("Max borrowable for User1:", maxBorrow / 1e18, "DAI");
        
        // Test 3: User1 borrows DAI
        console2.log("\n=== TEST 3: User1 Borrows DAI ===");
        uint256 borrowAmount = 5000 * 10**18; // 5000 DAI
        
        vm.startBroadcast(user1PrivateKey);
        lending.borrow(borrowAmount);
        vm.stopBroadcast();
        
        console2.log("User1 borrowed", borrowAmount / 1e18, "DAI");
        console2.log("User1 debt:", lending.debtDAI(user1) / 1e18, "DAI");
        console2.log("Total debt:", lending.totalDebtDAI() / 1e18, "DAI");
        console2.log("User1 DAI balance:", mockDAI.balanceOf(user1) / 1e18, "DAI");
        
        // Test 4: Check health factor
        console2.log("\n=== TEST 4: Check Health Factor ===");
        uint256 healthFactor = lending.healthFactor(user1);
        console2.log("User1 health factor:", healthFactor / 100, "%");
        console2.log("Is liquidatable:", lending.isLiquidatable(user1));
        
        // Test 5: User1 repays some debt
        console2.log("\n=== TEST 5: User1 Repays Debt ===");
        uint256 repayAmount = 2000 * 10**18; // 2000 DAI
        
        vm.startBroadcast(user1PrivateKey);
        lending.repay(repayAmount);
        vm.stopBroadcast();
        
        console2.log("User1 repaid", repayAmount / 1e18, "DAI");
        console2.log("User1 debt:", lending.debtDAI(user1) / 1e18, "DAI");
        console2.log("User1 DAI balance:", mockDAI.balanceOf(user1) / 1e18, "DAI");
        
        // Test 6: Check health factor after repayment
        console2.log("\n=== TEST 6: Health Factor After Repayment ===");
        healthFactor = lending.healthFactor(user1);
        console2.log("User1 health factor:", healthFactor / 100, "%");
        
        // Test 7: User1 withdraws some collateral
        console2.log("\n=== TEST 7: User1 Withdraws Collateral ===");
        uint256 withdrawAmount = 3 ether;
        
        vm.startBroadcast(user1PrivateKey);
        lending.withdraw(withdrawAmount);
        vm.stopBroadcast();
        
        console2.log("User1 withdrew", withdrawAmount / 1e18, "ETH");
        console2.log("User1 collateral:", lending.collateralETH(user1) / 1e18, "ETH");
        
        // Test 8: Price change simulation
        console2.log("\n=== TEST 8: Price Change Simulation ===");
        console2.log("Current ETH price: $", priceFeed.latestAnswer() / 1e8);
        
        // Drop price to $1500
        vm.startBroadcast(deployerPrivateKey);
        priceFeed.setPrice(1500 * 10**8);
        vm.stopBroadcast();
        
        console2.log("New ETH price: $", priceFeed.latestAnswer() / 1e8);
        
        healthFactor = lending.healthFactor(user1);
        console2.log("User1 health factor after price drop:", healthFactor / 100, "%");
        console2.log("Is liquidatable:", lending.isLiquidatable(user1));
        
        // Test 9: Liquidation simulation
        console2.log("\n=== TEST 9: Liquidation Simulation ===");
        
        // Drop price further to make position liquidatable
        vm.startBroadcast(deployerPrivateKey);
        priceFeed.setPrice(500 * 10**8); // $500 ETH
        vm.stopBroadcast();
        
        console2.log("ETH price dropped to: $", priceFeed.latestAnswer() / 1e8);
        
        healthFactor = lending.healthFactor(user1);
        console2.log("User1 health factor:", healthFactor / 100, "%");
        console2.log("Is liquidatable:", lending.isLiquidatable(user1));
        
        if (lending.isLiquidatable(user1)) {
            console2.log("Position is liquidatable! Liquidator can call liquidate()");
            
            // Give User2 some DAI for liquidation
            vm.startBroadcast(deployerPrivateKey);
            mockDAI.transfer(user2, 1000 * 10**18);
            vm.stopBroadcast();
            
            // Simulate liquidation (User2 as liquidator)
            uint256 debtToRepay = 1000 * 10**18; // 1000 DAI
            
            vm.startBroadcast(user2PrivateKey);
            lending.liquidate(user1, debtToRepay);
            vm.stopBroadcast();
            
            console2.log("User2 liquidated", debtToRepay / 1e18, "DAI of User1's debt");
            console2.log("User1 remaining debt:", lending.debtDAI(user1) / 1e18, "DAI");
            console2.log("User1 remaining collateral:", lending.collateralETH(user1) / 1e18, "ETH");
        }
        
        console2.log("\n=== TESTING COMPLETE ===");
        console2.log("All basic functionality tested successfully!");
    }
}
