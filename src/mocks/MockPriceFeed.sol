// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

/**
 * @title MockPriceFeed
 * @dev Minimal mock price feed for testing purposes only
 * @dev Returns ETH/USD price with configurable decimals
 * @dev Choice of 8 decimals for price precision while avoiding overflow
 * @dev TODO: In production, replace with Chainlink or other oracle
 */
contract MockPriceFeed {
    // Price with 8 decimals (e.g., 2000.00 = 200000000000)
    uint256 private _price;
    uint8 public constant decimals = 8;
    
    address public owner;
    
    event PriceUpdated(uint256 oldPrice, uint256 newPrice);
    event OwnershipTransferred(address indexed previousOwner, address indexed newOwner);
    
    error Unauthorized();
    error InvalidPrice();
    
    modifier onlyOwner() {
        if (msg.sender != owner) revert Unauthorized();
        _;
    }
    
    constructor(uint256 initialPrice) {
        if (initialPrice == 0) revert InvalidPrice();
        _price = initialPrice;
        owner = msg.sender;
    }
    
    /**
     * @dev Returns the latest ETH/USD price with 8 decimals
     * @return price ETH price in USD (8 decimals)
     * @dev TODO: In production, this would fetch from oracle
     */
    function latestAnswer() external view returns (uint256) {
        return _price;
    }
    
    /**
     * @dev Sets the ETH/USD price (owner only, for testing)
     * @param newPrice New price with 8 decimals
     * @dev TODO: Remove in production, use real oracle
     */
    function setPrice(uint256 newPrice) external onlyOwner {
        if (newPrice == 0) revert InvalidPrice();
        uint256 oldPrice = _price;
        _price = newPrice;
        emit PriceUpdated(oldPrice, newPrice);
    }
    
    /**
     * @dev Transfers ownership to new address
     * @param newOwner Address of new owner
     */
    function transferOwnership(address newOwner) external onlyOwner {
        if (newOwner == address(0)) revert InvalidPrice();
        address oldOwner = owner;
        owner = newOwner;
        emit OwnershipTransferred(oldOwner, newOwner);
    }
    
    /**
     * @dev Returns current price (alias for latestAnswer)
     */
    function getPrice() external view returns (uint256) {
        return _price;
    }
}
