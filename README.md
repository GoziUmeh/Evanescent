# Evanescent - Decentralized Hedge Fund

A sophisticated DeFi protocol for pooled investment management with democratic strategy governance and performance-based fee structures on the Stacks blockchain.

## Overview

Evanescent transforms traditional hedge fund management by bringing transparency, accessibility, and democratic governance to decentralized finance. The protocol enables investors to pool their STX tokens into a professionally managed fund where investment strategies are voted on by shareholders proportional to their stake.

## Core Features

### Pooled Investment Management
- **Deposit & Share Minting**: Investors deposit STX and receive proportional shares based on current Net Asset Value (NAV)
- **Dynamic Pricing**: Share prices adjust based on fund performance
- **Flexible Withdrawals**: Redeem shares for STX after lockup period
- **Minimum Deposit**: 1 STX minimum ensures meaningful participation

### Democratic Governance
- **Strategy Proposals**: Fund managers propose investment strategies with detailed allocations
- **Proportional Voting**: Voting power directly correlates to share ownership
- **Quorum Requirements**: 30% of total shares must participate for proposal execution
- **Time-Limited Voting**: One week voting periods ensure timely decision-making
- **Transparent Execution**: All approved strategies activate on-chain

### Performance-Based Fees

#### Management Fees (2% Annual)
- Charged on total assets under management
- Calculated per block for precision
- Collected by fund manager

#### Performance Fees (20%)
- Only charged on gains above high-water mark
- Prevents double-charging on recovered losses
- Aligns manager incentives with investor returns
- Updates high-water mark after collection

### Security Features
- **Lockup Periods**: 1-day (144 blocks) lockup prevents flash-loan attacks
- **Emergency Pause**: Contract can be paused in critical situations
- **Access Control**: Role-based permissions for sensitive operations
- **Input Validation**: All parameters validated before execution

## Smart Contract Architecture

### Data Structures

#### Investor Shares
Each investor's position tracks:
- Current share balance
- Deposit block height (for lockup enforcement)
- Total deposited amount
- Total withdrawn amount

#### Investment Strategies
Each strategy contains:
- Name and description
- Target and current allocation percentages
- Status (proposed, active, inactive)
- Creator and creation timestamp
- Investment totals and returns

#### Strategy Proposals
Voting proposals include:
- Associated strategy ID
- Voting end block height
- Vote tallies (for and against)
- Execution status
- Proposed action (activate, deactivate, adjust)

#### Performance Tracking
Historical snapshots record:
- Net Asset Value at specific blocks
- Total shares outstanding
- Share price at snapshot time

## Usage Guide

### For Investors

#### Depositing Funds
```clarity
(contract-call? .evanescent deposit u1000000) ;; Deposit 1 STX
```
Returns shares minted and amount deposited.

#### Checking Position
```clarity
(contract-call? .evanescent get-investor-info tx-sender)
```
Returns investor's shares, deposit block, and transaction history.

#### Calculating Withdrawal Value
```clarity
(contract-call? .evanescent calculate-withdrawal-value tx-sender)
```
Returns current STX value of your shares.

#### Withdrawing Funds
```clarity
(contract-call? .evanescent withdraw u100000) ;; Burn shares for STX
```
Must wait for lockup period to complete.

#### Voting on Strategies
```clarity
(contract-call? .evanescent vote-on-proposal u1 true) ;; Vote for proposal 1
```
Voting power equals your share balance.

### For Fund Managers

#### Initializing the Fund
```clarity
(contract-call? .evanescent initialize)
```
Sets up the contract for first use. Only callable once.

#### Proposing Strategies
```clarity
(contract-call? .evanescent propose-strategy 
    "DeFi Lending" 
    "Allocate funds to lending protocols for yield generation"
    u300000) ;; 30% target allocation
```

#### Creating Proposals for Voting
```clarity
(contract-call? .evanescent create-strategy-proposal u1 "activate")
```
Initiates voting period for strategy activation.

#### Executing Approved Proposals
```clarity
(contract-call? .evanescent execute-proposal u1)
```
Applies approved strategy changes after voting closes.

#### Updating Net Asset Value
```clarity
(contract-call? .evanescent update-nav u1050000) ;; 5% increase
```
Updates share price based on fund performance.

#### Collecting Management Fees
```clarity
(contract-call? .evanescent collect-management-fees)
```
Claims accrued management fees since last collection.

#### Collecting Performance Fees
```clarity
(contract-call? .evanescent collect-performance-fees)
```
Claims performance fees on gains above high-water mark.

#### Emergency Controls
```clarity
(contract-call? .evanescent pause-contract)
(contract-call? .evanescent unpause-contract)
```

#### Transferring Management
```clarity
(contract-call? .evanescent transfer-management 'ST1PQHQKV0RJXZFY1DGX8MNSNYVE3VGZJSRTPGZGM)
```

## Constants & Parameters

### Precision & Calculations
- **PRECISION**: 1,000,000 (6 decimal places for percentage calculations)
- **MIN-DEPOSIT**: 1,000,000 micro-STX (1 STX)

### Time Periods (in blocks)
- **LOCKUP-PERIOD**: 144 blocks (~1 day with 10-minute blocks)
- **VOTING-PERIOD**: 1,008 blocks (~1 week)

### Fee Rates
- **PERFORMANCE-FEE-RATE**: 200,000 (20% in PRECISION format)
- **MANAGEMENT-FEE-RATE**: 20,000 (2% annually in PRECISION format)

### Governance
- **QUORUM-THRESHOLD**: 300,000 (30% of total shares must vote)

## Error Codes Reference

| Code | Error | Description |
|------|-------|-------------|
| 100 | ERR-NOT-AUTHORIZED | Caller lacks permission for operation |
| 101 | ERR-ALREADY-INITIALIZED | Contract already initialized |
| 102 | ERR-NOT-INITIALIZED | Contract not yet initialized |
| 103 | ERR-INVALID-AMOUNT | Amount is zero or invalid |
| 104 | ERR-INSUFFICIENT-BALANCE | Insufficient funds for operation |
| 105 | ERR-INVALID-STRATEGY | Strategy ID doesn't exist |
| 106 | ERR-STRATEGY-ALREADY-EXISTS | Strategy with ID already exists |
| 107 | ERR-VOTING-CLOSED | Voting period has ended |
| 108 | ERR-ALREADY-VOTED | User already voted on proposal |
| 109 | ERR-INVALID-PERCENTAGE | Percentage exceeds 100% |
| 110 | ERR-LOCKUP-ACTIVE | Lockup period not yet completed |
| 111 | ERR-NO-SHARES | User has no shares in fund |
| 112 | ERR-STRATEGY-NOT-APPROVED | Proposal voting failed |
| 113 | ERR-EXECUTION-FAILED | Proposal execution failed |
| 114 | ERR-HIGH-WATER-MARK-NOT-EXCEEDED | No performance fee due |
| 115 | ERR-PAUSED | Contract is paused |
| 116 | ERR-MINIMUM-NOT-MET | Deposit below minimum |

## Read-Only Functions

### Get Fund Information
```clarity
(contract-call? .evanescent get-fund-info)
```
Returns total assets, shares, share price, high-water mark, and manager.

### Get Strategy Details
```clarity
(contract-call? .evanescent get-strategy u1)
```
Returns complete strategy information.

### Get Proposal Details
```clarity
(contract-call? .evanescent get-proposal u1)
```
Returns proposal voting status and results.

### Check Voting Power
```clarity
(contract-call? .evanescent get-voting-power tx-sender)
```
Returns number of shares (voting power).

### Check Vote Status
```clarity
(contract-call? .evanescent has-voted u1 tx-sender)
```
Returns whether user has voted on proposal.

## Economic Model

### Share Pricing Mechanism
```
Share Price = Total Assets / Total Shares
Shares Minted = Deposit Amount × PRECISION / Share Price
Withdrawal Amount = Shares × Share Price / PRECISION
```

### Fee Calculations

#### Management Fee
```
Annual Fee = Total Assets × 2%
Per Block Fee = (Assets × Management Rate × Blocks Elapsed) / (PRECISION × Annual Blocks)
```

#### Performance Fee
```
Performance Gain = Current NAV - High Water Mark
Total Gain Value = Performance Gain × Total Shares / PRECISION
Fee Amount = Total Gain Value × 20% / PRECISION
```

### Voting Requirements
```
Total Votes = Votes For + Votes Against
Quorum Met = (Total Votes × PRECISION) >= (Total Shares × 30%)
Approved = Votes For > Votes Against
```

## Deployment

### Deployment Steps
1. Deploy contract to Stacks blockchain
2. Call `initialize` function as contract owner
3. Verify contract state is ready
4. Begin accepting deposits

### Post-Deployment Configuration
- Set initial fund manager (defaults to deployer)
- Create initial investment strategies
- Submit strategies for governance approval
- Begin fund operations

## Security Considerations

### Access Control
- Only fund manager can propose strategies and collect fees
- Only fund manager can update NAV and pause contract
- Only investors with shares can vote
- Management can be transferred to new principal

### Economic Security
- Lockup periods prevent flash-loan manipulation
- Quorum requirements prevent governance attacks by small holders
- High-water mark prevents fee abuse
- Minimum deposits prevent dust spam

### Operational Security
- Emergency pause functionality for critical issues
- All state changes emit events through return values
- Input validation on all public functions
- Safe math operations (Clarity's built-in safety)

## Use Cases

### For Individual Investors
- Gain exposure to professionally managed DeFi strategies
- Participate in governance of investment decisions
- Access institutional-grade portfolio management
- Benefit from pooled liquidity and reduced gas costs

### For Fund Managers
- Launch transparent, on-chain investment funds
- Earn performance-aligned fees
- Build reputation through verifiable track record
- Access decentralized capital pools

### For DAOs and Treasury Management
- Diversify treasury assets with professional management
- Maintain governance control over strategy decisions
- Generate yield on idle treasury funds
- Track performance with on-chain transparency

## Ecosystem Impact

### Democratizing Finance
Evanescent removes barriers to sophisticated investment management by:
- Eliminating minimum investment requirements beyond 1 STX
- Providing transparent, auditable fund operations
- Enabling democratic participation in strategy decisions
- Reducing fees through disintermediation

### Innovation in DeFi
The protocol introduces:
- Performance-based fee structures to DeFi
- Democratic governance for active fund management
- High-water mark accounting on-chain
- Professional asset management primitives

### Building on Stacks
Leverages Stacks unique features:
- Bitcoin settlement for security
- Clarity language for predictable, safe smart contracts
- STX token as native fund currency
- Stacks NFT and DeFi ecosystem integration potential

## Future Enhancements

### Planned Features
- Multi-asset support (SIP-010 tokens)
- Automated strategy execution through oracles
- Delegation of voting power
- Strategy performance analytics dashboard
- Integration with DeFi protocols (DEXs, lending, staking)
- Time-weighted average price (TWAP) for NAV updates
- Milestone-based performance tracking

### Potential Integrations
- ALEX DeFi integration for swaps and lending
- StackSwap liquidity provision
- Arkadiko stablecoin strategies
- Bitcoin layer integration via Stacks
