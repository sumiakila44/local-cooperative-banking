
A decentralized cooperative banking system built on Clarity that enables community members to pool resources, provide loans to each other, and share interest earnings transparently.

## Overview

This smart contract facilitates a transparent, member-owned banking cooperative where participants can:

- Join as members by depositing initial capital
- Contribute additional funds to increase their stake
- Request loans backed by collateral
- Repay loans with interest
- Earn proportional interest based on their capital contribution
- Vote on critical parameters and loan approvals
- Withdraw their capital subject to availability

## Core Features

### Membership Management
- Members join by depositing minimum required capital
- Each member receives shares proportional to their contribution
- Members can increase their stake through additional deposits
- Capital withdrawal available when sufficient liquidity exists

### Lending System
- Members can request loans up to a multiple of their contributed capital
- Loans require collateral and have configurable interest rates
- Repayment schedules tracked on-chain
- Defaulted loans result in collateral seizure

### Interest Distribution
- Interest collected from borrowers flows into a shared pool
- Members earn returns proportional to their capital contribution
- Transparent calculation and distribution mechanism

### Governance
- Members vote on loan approvals for large amounts
- Parameter adjustments require member consensus
- Emergency pause functionality for contract security

## Technical Details

- **Language**: Clarity
- **Platform**: Stacks Blockchain
- **Development Tool**: Clarinet

## Getting Started

### Prerequisites
- Clarinet CLI installed
- Node.js and npm

### Installation

```bash
clarinet check
clarinet test
```

### Configuration

Edit `Clarinet.toml` to adjust deployment parameters.

## Contract Functions

### Member Operations
- `join-cooperative`: Become a member with initial deposit
- `add-capital`: Increase capital contribution
- `withdraw-capital`: Remove capital when available
- `claim-interest`: Collect earned interest

### Loan Operations
- `request-loan`: Apply for a loan with collateral
- `approve-loan`: Admin/governance approves loan
- `repay-loan`: Make loan repayment with interest
- `default-loan`: Handle defaulted loans

### Governance
- `vote-on-proposal`: Cast vote on cooperative matters
- `update-parameters`: Modify operational parameters

## Security Considerations

- All funds are held by the contract
- No external contract calls or traits
- Role-based access control
- Emergency pause mechanism
- Collateral requirements prevent over-lending

## License

MIT
