// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Script, console2} from "forge-std/Script.sol";
import {CollateralLending} from "../src/CollateralLending.sol";
import {MockDAI} from "../src/MockDAI.sol";
import {MockPriceFeed} from "../src/mocks/MockPriceFeed.sol";

/**
 * @title Deploy.s.sol
 * @dev Deployment script for the collateralized lending protocol
 * @dev Run with: forge script script/Deploy.s.sol --rpc-url <RPC_URL> --broadcast
 */
contract DeployScript is Script {
    // ETH price: $2000 (8 decimals)
    uint256 public constant INITIAL_ETH_PRICE = 2000 * 10**8;
    
    function run() external {
        uint256 deployerPrivateKey = vm.envUint("PRIVATE_KEY");
        address deployer = vm.addr(deployerPrivateKey);
        
        console2.log("Deploying contracts with address:", deployer);
        
        vm.startBroadcast(deployerPrivateKey);
        
        // Deploy MockDAI
        console2.log("Deploying MockDAI...");
        MockDAI mockDAI = new MockDAI();
        console2.log("MockDAI deployed at:", address(mockDAI));
        
        // Deploy MockPriceFeed
        console2.log("Deploying MockPriceFeed...");
        MockPriceFeed priceFeed = new MockPriceFeed(INITIAL_ETH_PRICE);
        console2.log("MockPriceFeed deployed at:", address(priceFeed));
        
        // Deploy CollateralLending
        console2.log("Deploying CollateralLending...");
        CollateralLending lending = new CollateralLending(
            address(mockDAI),
            address(priceFeed)
        );
        console2.log("CollateralLending deployed at:", address(lending));
        
        // Setup MockDAI to allow lending contract to mint/burn
        console2.log("Setting up MockDAI permissions...");
        mockDAI.setLendingContract(address(lending));
        
        vm.stopBroadcast();
        
        console2.log("\n=== DEPLOYMENT SUMMARY ===");
        console2.log("MockDAI:", address(mockDAI));
        console2.log("MockPriceFeed:", address(priceFeed));
        console2.log("CollateralLending:", address(lending));
        console2.log("Initial ETH Price: $", INITIAL_ETH_PRICE / 10**8);
        console2.log("LTV: 50%");
        console2.log("Liquidation Threshold: 55%");
        console2.log("Liquidation Bonus: 5%");
        console2.log("========================\n");
        
        // Verify deployment
        console2.log("=== VERIFICATION ===");
        console2.log("MockDAI name:", mockDAI.name());
        console2.log("MockDAI symbol:", mockDAI.symbol());
        console2.log("MockDAI decimals:", mockDAI.decimals());
        console2.log("MockDAI total supply:", mockDAI.totalSupply() / 10**18, "DAI");
        console2.log("MockDAI lending contract:", mockDAI.lendingContract());
        console2.log("PriceFeed decimals:", priceFeed.decimals());
        console2.log("PriceFeed price:", priceFeed.latestAnswer() / 10**8, "USD");
        console2.log("Lending debt token:", address(lending.debtToken()));
        console2.log("Lending price feed:", address(lending.priceFeed()));
        console2.log("Lending owner:", lending.owner());
        console2.log("==================\n");
    }
}

