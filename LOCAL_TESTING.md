# Local Testing Guide

This guide shows you how to run the collateralized lending protocol locally for testing and experimentation.

## 🚀 Quick Start

### Step 1: Start Local Blockchain
```bash
# Terminal 1: Start Anvil (local Ethereum node)
anvil
```

You'll see output like:
```
Available Accounts
==================
(0) "0xf39Fd6e51aad88F6F4ce6aB8827279cffFb92266" (10000 ETH)
(1) "0x70997970C51812dc3A010C7d01b50e0d17dc79C8" (10000 ETH)
(2) "0x3C44CdDdB6a900fa2b585dd299e03d12FA4293BC" (10000 ETH)
...

Private Keys
==================
(0) 0xac0974bec39a17e36ba4a6b4d238ff944bacb478cbed5efcae784d7bf4f2ff80
(1) 0x59c6995e998f97a5a0044966f0945389dc9e86dae88c7a8412f4603b6b78690d
(2) 0x5de4111afa1a4b94908f83103eb1f1706367c2e68ca870fc3fb9a804cdab365a
...

Listening on 127.0.0.1:8545
```

### Step 2: Deploy Contracts
```bash
# Terminal 2: Deploy contracts
export PRIVATE_KEY=0xac0974bec39a17e36ba4a6b4d238ff944bacb478cbed5efcae784d7bf4f2ff80
forge script script/Deploy.s.sol --rpc-url http://localhost:8545 --broadcast
```

**Expected Output:**
```
MockDAI deployed at: 0x5FbDB2315678afecb367f032d93F642f64180aa3
MockPriceFeed deployed at: 0xe7f1725E7734CE288F8367e1Bb143E90bb3F0512
CollateralLending deployed at: 0x9fE46736679d2D9a65F0992F2272dE9f3c7fa6e0
```

### Step 3: Run Local Testing Script
```bash
# Run comprehensive local test
forge script script/TestLocal.s.sol --rpc-url http://localhost:8545 --broadcast
```

**Expected Output:**
```
=== LOCAL TESTING SCRIPT ===
User1: 0x70997970C51812dc3A010C7d01b50e0d17dc79C8
User2: 0x3C44CdDdB6a900fa2b585dd299e03d12FA4293BC

=== TEST 1: User1 Deposits ETH ===
User1 deposited 10 ETH
User1 collateral: 10 ETH
Total collateral: 10 ETH

=== TEST 2: Check Max Borrowable ===
Max borrowable for User1: 10000 DAI

=== TEST 3: User1 Borrows DAI ===
User1 borrowed 5000 DAI
User1 debt: 5000 DAI
User1 health factor: 400 %

=== TEST 4-9: Additional tests...
=== TESTING COMPLETE ===
All basic functionality tested successfully!
```

## 🔧 Manual Testing with Cast

### Set Environment Variables
```bash
# Use the private key from Anvil output
export PRIVATE_KEY=0xac0974bec39a17e36ba4a6b4d238ff944bacb478cbed5efcae784d7bf4f2ff80

# Set contract addresses (from successful deployment)
export LENDING_CONTRACT=0x0165878A594ca255338adfa4d48449f69242Eb8F
export MOCKDAI_CONTRACT=0xDc64a140Aa3E981100a9becA4E685f962f0cF6C9
export PRICE_FEED=0x5FC8d32690cc91D4c39d9d3abcBD16989F875707
```

### Test Basic Operations

#### 1. Deposit ETH
```bash
# User1 deposits 10 ETH
cast send $LENDING_CONTRACT "deposit()" \
  --value 10ether \
  --private-key 0x59c6995e998f97a5a0044966f0945389dc9e86dae88c7a8412f4603b6b78690d \
  --rpc-url http://localhost:8545
```

#### 2. Check Collateral
```bash
# Check User1's collateral
cast call $LENDING_CONTRACT "collateralETH(address)" \
  0x70997970C51812dc3A010C7d01b50e0d17dc79C8 \
  --rpc-url http://localhost:8545
```

#### 3. Check Max Borrowable
```bash
# Check how much User1 can borrow
cast call $LENDING_CONTRACT "maxBorrowableDai(address)" \
  0x70997970C51812dc3A010C7d01b50e0d17dc79C8 \
  --rpc-url http://localhost:8545
```

#### 4. Borrow DAI
```bash
# User1 borrows 5000 DAI
cast send $LENDING_CONTRACT "borrow(uint256)" \
  5000000000000000000000 \
  --private-key 0x59c6995e998f97a5a0044966f0945389dc9e86dae88c7a8412f4603b6b78690d \
  --rpc-url http://localhost:8545
```

#### 5. Check Health Factor
```bash
# Check User1's health factor
cast call $LENDING_CONTRACT "healthFactor(address)" \
  0x70997970C51812dc3A010C7d01b50e0d17dc79C8 \
  --rpc-url http://localhost:8545
```

#### 6. Repay Debt
```bash
# User1 repays 2000 DAI
cast send $LENDING_CONTRACT "repay(uint256)" \
  2000000000000000000000 \
  --private-key 0x59c6995e998f97a5a0044966f0945389dc9e86dae88c7a8412f4603b6b78690d \
  --rpc-url http://localhost:8545
```

#### 7. Withdraw Collateral
```bash
# User1 withdraws 3 ETH
cast send $LENDING_CONTRACT "withdraw(uint256)" \
  3000000000000000000 \
  --private-key 0x59c6995e998f97a5a0044966f0945389dc9e86dae88c7a8412f4603b6b78690d \
  --rpc-url http://localhost:8545
```

## 🧪 Advanced Testing Scenarios

### Test Price Changes
```bash
# Check current ETH price
cast call $PRICE_FEED "latestAnswer()" --rpc-url http://localhost:8545

# Change ETH price to $1500
cast send $PRICE_FEED "setPrice(uint256)" \
  150000000000 \
  --private-key $PRIVATE_KEY \
  --rpc-url http://localhost:8545

# Check health factor after price change
cast call $LENDING_CONTRACT "healthFactor(address)" \
  0x70997970C51812dc3A010C7d01b50e0d17dc79C8 \
  --rpc-url http://localhost:8545
```

### Test Liquidation
```bash
# Drop price to make position liquidatable ($500)
cast send $PRICE_FEED "setPrice(uint256)" \
  50000000000 \
  --private-key $PRIVATE_KEY \
  --rpc-url http://localhost:8545

# Check if position is liquidatable
cast call $LENDING_CONTRACT "isLiquidatable(address)" \
  0x70997970C51812dc3A010C7d01b50e0d17dc79C8 \
  --rpc-url http://localhost:8545

# Liquidate position (User2 as liquidator)
cast send $LENDING_CONTRACT "liquidate(address,uint256)" \
  0x70997970C51812dc3A010C7d01b50e0d17dc79C8 \
  1000000000000000000000 \
  --private-key 0x5de4111afa1a4b94908f83103eb1f1706367c2e68ca870fc3fb9a804cdab365a \
  --rpc-url http://localhost:8545
```

## 📊 Monitoring and Debugging

### Check Contract State
```bash
# Get total collateral in protocol
cast call $LENDING_CONTRACT "totalCollateralETH()" --rpc-url http://localhost:8545

# Get total debt in protocol
cast call $LENDING_CONTRACT "totalDebtDAI()" --rpc-url http://localhost:8545

# Get user's position details
cast call $LENDING_CONTRACT "getPosition(address)" \
  0x70997970C51812dc3A010C7d01b50e0d17dc79C8 \
  --rpc-url http://localhost:8545
```

### Check Token Balances
```bash
# Check User1's DAI balance
cast call $MOCKDAI_CONTRACT "balanceOf(address)" \
  0x70997970C51812dc3A010C7d01b50e0d17dc79C8 \
  --rpc-url http://localhost:8545

# Check User1's ETH balance
cast balance 0x70997970C51812dc3A010C7d01b50e0d17dc79C8 --rpc-url http://localhost:8545
```

## 🎯 Testing Checklist

### Basic Functionality
- [ ] Deploy contracts successfully
- [ ] Deposit ETH as collateral
- [ ] Check max borrowable amount
- [ ] Borrow DAI against collateral
- [ ] Check health factor
- [ ] Repay DAI debt
- [ ] Withdraw ETH collateral

### Advanced Scenarios
- [ ] Test price changes and health factor impact
- [ ] Test liquidation mechanics
- [ ] Test multiple users
- [ ] Test edge cases (zero amounts, insufficient funds)
- [ ] Test error conditions

### Security Testing
- [ ] Test access control (non-owner functions)
- [ ] Test input validation
- [ ] Test reentrancy protection
- [ ] Test health factor checks

## 🚨 Troubleshooting

### Common Issues

**1. "environment variable `ETHERSCAN_API_KEY` not found"**
- **Solution**: Comment out the etherscan section in `foundry.toml` for local testing
- **Fix**: The etherscan configuration is optional and not needed for local testing

**2. "environment variable `PRIVATE_KEY` not found"**
- **Solution**: Set the PRIVATE_KEY environment variable
- **Fix**: `export PRIVATE_KEY=0xac0974bec39a17e36ba4a6b4d238ff944bacb478cbed5efcae784d7bf4f2ff80`

**3. "Insufficient funds" error**
- Make sure you're using the correct private key
- Check that the account has enough ETH

**4. "Transaction failed" error**
- Check if the transaction would make position unhealthy
- Verify input parameters are correct

**5. "Contract not found" error**
- Make sure contracts are deployed
- Check contract addresses are correct

**6. "Price feed error"**
- Verify price feed is deployed and accessible
- Check price feed owner permissions

### Debug Commands
```bash
# Check transaction status
cast tx <TX_HASH> --rpc-url http://localhost:8545

# Get transaction receipt
cast receipt <TX_HASH> --rpc-url http://localhost:8545

# Check contract code
cast code <CONTRACT_ADDRESS> --rpc-url http://localhost:8545
```

## 🎉 Success Indicators

You know your local testing is working when:
- ✅ Contracts deploy without errors
- ✅ Users can deposit ETH and borrow DAI
- ✅ Health factors calculate correctly (400% for healthy positions)
- ✅ Price changes affect positions as expected
- ✅ Repayment improves health factors (666% after partial repayment)
- ✅ Withdrawals work safely with health checks
- ✅ All basic operations complete successfully

## 📊 **Verified Test Results**

Based on successful local testing:
- **Deposit**: 10 ETH → 10 ETH collateral recorded
- **Max Borrowable**: 10,000 DAI (50% LTV of $20,000)
- **Borrow**: 5,000 DAI → Health factor 400%
- **Repay**: 2,000 DAI → Health factor improves to 666%
- **Withdraw**: 3 ETH → Remaining 7 ETH collateral
- **Price Drop**: $2,000 → $500 → Health factor 116% (still safe)

Happy testing! 🚀
