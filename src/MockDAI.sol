// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import "@openzeppelin/contracts/token/ERC20/ERC20.sol";
import "@openzeppelin/contracts/access/Ownable.sol";

/**
 * @title MockDAI
 * @dev Mock DAI stablecoin for testing the lending protocol
 * @dev Mint/Burn restricted to lending contract only
 * @dev Gas cost: ~50k for mint, ~30k for burn
 */
contract MockDAI is ERC20, Ownable {
    // Lending contract that can mint/burn tokens
    address public lendingContract;
    
    event LendingContractSet(address indexed oldContract, address indexed newContract);
    
    error Unauthorized();
    error InvalidAddress();
    
    modifier onlyLendingContract() {
        if (msg.sender != lendingContract) revert Unauthorized();
        _;
    }
    
    constructor() ERC20("Mock DAI", "mDAI") Ownable(msg.sender) {
        // Initial supply of 1M DAI for testing
        _mint(msg.sender, 1_000_000 * 10**decimals());
    }
    
    /**
     * @dev Sets the lending contract address (owner only)
     * @param _lendingContract Address of the lending contract
     */
    function setLendingContract(address _lendingContract) external onlyOwner {
        if (_lendingContract == address(0)) revert InvalidAddress();
        address oldContract = lendingContract;
        lendingContract = _lendingContract;
        emit LendingContractSet(oldContract, _lendingContract);
    }
    
    /**
     * @dev Mints new tokens (lending contract only)
     * @param to Recipient address
     * @param amount Amount to mint
     * @dev Gas cost: ~50k
     */
    function mint(address to, uint256 amount) external onlyLendingContract {
        _mint(to, amount);
    }
    
    /**
     * @dev Burns tokens from sender (lending contract only)
     * @param from Address to burn from
     * @param amount Amount to burn
     * @dev Gas cost: ~30k
     */
    function burn(address from, uint256 amount) external onlyLendingContract {
        _burn(from, amount);
    }
    
    /**
     * @dev Burns tokens from sender (public burn)
     * @param amount Amount to burn
     */
    function burn(uint256 amount) external {
        _burn(msg.sender, amount);
    }
}
