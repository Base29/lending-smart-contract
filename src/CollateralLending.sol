// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import "@openzeppelin/contracts/utils/ReentrancyGuard.sol";
import "@openzeppelin/contracts/access/Ownable.sol";
import "./MockDAI.sol";
import "./mocks/MockPriceFeed.sol";

/**
 * @title CollateralLending
 * @dev Simple collateralized lending protocol for ETH collateral and MockDAI debt
 * @dev Single asset collateral (ETH) with single debt asset (MockDAI)
 * @dev LTV: 50%, Liquidation threshold: 55%
 * @dev TODO: Add interest accrual mechanism
 * @dev TODO: Add protocol fees
 * @dev TODO: Add multiple collateral types
 */
contract CollateralLending is ReentrancyGuard, Ownable {
    // ============ CONSTANTS ============
    
    /// @dev 50% LTV in basis points (5000 / 10000 = 0.5)
    uint256 public constant LTV_BPS = 5000;
    
    /// @dev 55% liquidation threshold in basis points (5500 / 10000 = 0.55)
    uint256 public constant LIQ_THRESHOLD_BPS = 5500;
    
    /// @dev Basis points denominator (100%)
    uint256 public constant BPS_DENOM = 10000;
    
    /// @dev Liquidation bonus: 5% (500 / 10000 = 0.05)
    uint256 public constant LIQUIDATION_BONUS_BPS = 500;
    
    // ============ STATE VARIABLES ============
    
    /// @dev MockDAI token contract
    MockDAI public immutable debtToken;
    
    /// @dev Price feed for ETH/USD
    MockPriceFeed public priceFeed;
    
    /// @dev User's ETH collateral balance
    mapping(address => uint256) public collateralETH;
    
    /// @dev User's MockDAI debt balance
    mapping(address => uint256) public debtDAI;
    
    /// @dev Total ETH collateral in the protocol
    uint256 public totalCollateralETH;
    
    /// @dev Total MockDAI debt in the protocol
    uint256 public totalDebtDAI;
    
    // ============ EVENTS ============
    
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
    
    // ============ ERRORS ============
    
    error InvalidAmount();
    error InsufficientCollateral();
    error HealthCheckFailed();
    error Underwater();
    error Unauthorized();
    error InvalidAddress();
    error PriceFeedError();
    
    // ============ MODIFIERS ============
    
    modifier validAmount(uint256 amount) {
        if (amount == 0) revert InvalidAmount();
        _;
    }
    
    modifier validAddress(address addr) {
        if (addr == address(0)) revert InvalidAddress();
        _;
    }
    
    // ============ CONSTRUCTOR ============
    
    /**
     * @dev Constructor sets up the lending protocol
     * @param _debtToken MockDAI token address
     * @param _priceFeed Price feed address
     * @dev Gas cost: ~200k
     */
    constructor(
        address _debtToken,
        address _priceFeed
    ) Ownable(msg.sender) validAddress(_debtToken) validAddress(_priceFeed) {
        debtToken = MockDAI(_debtToken);
        priceFeed = MockPriceFeed(_priceFeed);
    }
    
    // ============ CORE FUNCTIONS ============
    
    /**
     * @dev Deposit ETH as collateral
     * @dev Gas cost: ~45k
     */
    function deposit() external payable nonReentrant validAmount(msg.value) {
        // Update state
        collateralETH[msg.sender] += msg.value;
        totalCollateralETH += msg.value;
        
        emit Deposited(msg.sender, msg.value);
    }
    
    /**
     * @dev Withdraw ETH collateral (fails if health check fails)
     * @param amount Amount of ETH to withdraw
     * @dev Gas cost: ~35k
     */
    function withdraw(uint256 amount) external nonReentrant validAmount(amount) {
        if (collateralETH[msg.sender] < amount) revert InsufficientCollateral();
        
        // Check health factor before withdrawal
        uint256 newCollateral = collateralETH[msg.sender] - amount;
        if (debtDAI[msg.sender] > 0) {
            uint256 calculatedHealthFactor = _calculateHealthFactor(msg.sender, newCollateral);
            if (calculatedHealthFactor < BPS_DENOM) revert HealthCheckFailed();
        }
        
        // Update state
        collateralETH[msg.sender] = newCollateral;
        totalCollateralETH -= amount;
        
        // Transfer ETH
        (bool success, ) = msg.sender.call{value: amount}("");
        if (!success) revert();
        
        emit Withdrawn(msg.sender, amount);
    }
    
    /**
     * @dev Borrow MockDAI against ETH collateral
     * @param amount Amount of MockDAI to borrow
     * @dev Gas cost: ~80k
     */
    function borrow(uint256 amount) external nonReentrant validAmount(amount) {
        uint256 maxBorrowable = maxBorrowableDai(msg.sender);
        if (amount > maxBorrowable) revert HealthCheckFailed();
        
        // Update state
        debtDAI[msg.sender] += amount;
        totalDebtDAI += amount;
        
        // Mint MockDAI to user
        debtToken.mint(msg.sender, amount);
        
        emit Borrowed(msg.sender, amount);
    }
    
    /**
     * @dev Repay MockDAI debt
     * @param amount Amount of MockDAI to repay
     * @dev Gas cost: ~60k
     */
    function repay(uint256 amount) external nonReentrant validAmount(amount) {
        if (debtDAI[msg.sender] < amount) revert InvalidAmount();
        
        // Burn MockDAI from user
        debtToken.burn(msg.sender, amount);
        
        // Update state
        debtDAI[msg.sender] -= amount;
        totalDebtDAI -= amount;
        
        emit Repaid(msg.sender, amount);
    }
    
    /**
     * @dev Liquidate an underwater position
     * @param user Address of user to liquidate
     * @param debtAmount Amount of debt to repay
     * @dev Gas cost: ~90k
     */
    function liquidate(
        address user,
        uint256 debtAmount
    ) external nonReentrant validAddress(user) validAmount(debtAmount) {
        uint256 userHealthFactor = healthFactor(user);
        if (userHealthFactor >= LIQ_THRESHOLD_BPS) revert HealthCheckFailed();
        
        if (debtDAI[user] < debtAmount) revert InvalidAmount();
        
        // Calculate collateral to seize
        uint256 ethPrice = getEthPrice();
        uint256 collateralValue = (debtAmount * 10**8) / ethPrice; // Convert to ETH amount (18 decimals)
        uint256 liquidationBonus = (collateralValue * LIQUIDATION_BONUS_BPS) / BPS_DENOM;
        uint256 totalCollateralSeized = collateralValue + liquidationBonus;
        
        if (collateralETH[user] < totalCollateralSeized) revert InvalidAmount();
        
        // Burn debt from liquidator
        debtToken.burn(msg.sender, debtAmount);
        
        // Update user state
        debtDAI[user] -= debtAmount;
        totalDebtDAI -= debtAmount;
        collateralETH[user] -= totalCollateralSeized;
        totalCollateralETH -= totalCollateralSeized;
        
        // Transfer collateral to liquidator
        (bool success, ) = msg.sender.call{value: totalCollateralSeized}("");
        if (!success) revert();
        
        emit Liquidated(user, msg.sender, totalCollateralSeized, debtAmount);
    }
    
    // ============ VIEW FUNCTIONS ============
    
    /**
     * @dev Get current ETH price in USD (8 decimals)
     * @return price ETH price in USD
     */
    function getEthPrice() public view returns (uint256) {
        return priceFeed.latestAnswer();
    }
    
    /**
     * @dev Calculate user's collateral value in MockDAI
     * @param user User address
     * @return value Collateral value in MockDAI (18 decimals)
     */
    function collateralValueInDai(address user) public view returns (uint256) {
        uint256 ethAmount = collateralETH[user];
        if (ethAmount == 0) return 0;
        
        uint256 ethPrice = getEthPrice();
        // Convert ETH to USD, then to DAI (assuming 1:1 USD:DAI)
        // ETH amount (18 decimals) * ETH price (8 decimals) / 10^8 to get 18 decimals
        return (ethAmount * ethPrice) / 10**8;
    }
    
    /**
     * @dev Calculate maximum borrowable MockDAI for user
     * @param user User address
     * @return maxBorrowable Maximum borrowable amount (remaining after existing debt)
     */
    function maxBorrowableDai(address user) public view returns (uint256) {
        uint256 collateralValue = collateralValueInDai(user);
        uint256 maxTotalDebt = (collateralValue * LTV_BPS) / BPS_DENOM;
        uint256 existingDebt = debtDAI[user];
        
        if (existingDebt >= maxTotalDebt) return 0;
        return maxTotalDebt - existingDebt;
    }
    
    /**
     * @dev Calculate user's health factor (higher is better)
     * @param user User address
     * @return healthFactor Health factor in basis points
     */
    function healthFactor(address user) public view returns (uint256) {
        uint256 debt = debtDAI[user];
        if (debt == 0) return type(uint256).max;
        
        uint256 collateralValue = collateralValueInDai(user);
        return (collateralValue * BPS_DENOM) / debt;
    }
    
    /**
     * @dev Check if user position is liquidatable
     * @param user User address
     * @return liquidatable True if position can be liquidated
     */
    function isLiquidatable(address user) external view returns (bool) {
        return healthFactor(user) < LIQ_THRESHOLD_BPS;
    }
    
    /**
     * @dev Get user's position details
     * @param user User address
     * @return collateral ETH collateral amount
     * @return debt MockDAI debt amount
     * @return collateralValue Collateral value in MockDAI
     * @return userHealthFactor Current health factor
     */
    function getPosition(
        address user
    ) external view returns (
        uint256 collateral,
        uint256 debt,
        uint256 collateralValue,
        uint256 userHealthFactor
    ) {
        collateral = collateralETH[user];
        debt = debtDAI[user];
        collateralValue = collateralValueInDai(user);
        userHealthFactor = this.healthFactor(user);
    }
    
    // ============ ADMIN FUNCTIONS ============
    
    /**
     * @dev Update price feed address (owner only)
     * @param newPriceFeed New price feed address
     * @dev TODO: Remove in production, use immutable oracle
     */
    function setPriceFeed(address newPriceFeed) external onlyOwner validAddress(newPriceFeed) {
        address oldFeed = address(priceFeed);
        priceFeed = MockPriceFeed(newPriceFeed);
        emit PriceFeedUpdated(oldFeed, newPriceFeed);
    }
    
    // ============ INTERNAL FUNCTIONS ============
    
    /**
     * @dev Calculate health factor for given collateral amount
     * @param user User address
     * @param collateralAmount Collateral amount to check
     * @return healthFactor Health factor in basis points
     */
    function _calculateHealthFactor(
        address user,
        uint256 collateralAmount
    ) internal view returns (uint256) {
        uint256 debt = debtDAI[user];
        if (debt == 0) return type(uint256).max;
        
        uint256 ethPrice = getEthPrice();
        uint256 collateralValue = (collateralAmount * ethPrice) / 10**8;
        return (collateralValue * BPS_DENOM) / debt;
    }
    
    // ============ FALLBACK ============
    
    /**
     * @dev Reject direct ETH transfers
     */
    receive() external payable {
        revert();
    }
}
