
A blockchain-based digital will and inheritance management system built on Stacks with Clarity smart contracts. This system enables secure, automated transfer of digital assets to designated beneficiaries based on predefined conditions and time-based triggers.

## Overview

The Digital Inheritance Vault provides a trustless, transparent mechanism for managing digital asset inheritance without relying on traditional intermediaries. Asset owners can configure their vault with beneficiaries, specify distribution rules, and establish verification conditions that automatically execute when triggered.

## Core Functionality

### Vault Management
- Create personal inheritance vaults with customizable parameters
- Lock STX tokens and define asset allocation percentages
- Set activation conditions based on inactivity periods
- Modify beneficiary arrangements while vault remains inactive
- Emergency unlock mechanisms with extended waiting periods

### Beneficiary Configuration
- Register multiple beneficiaries with weighted distribution shares
- Assign fallback beneficiaries for redundancy
- Update beneficiary details and allocation percentages
- Remove beneficiaries before vault activation

### Activation & Distribution
- Automatic vault activation after owner inactivity threshold
- Grace period allowing owner to cancel pending activations
- Proportional asset distribution to all valid beneficiaries
- Claim-based withdrawal system for beneficiaries
- Status tracking throughout the inheritance lifecycle

### Security Features
- Owner-only administrative functions
- Time-locked activation preventing premature claims
- Heartbeat mechanism proving ongoing owner activity
- Dispute resolution periods for contested inheritances
- Immutable audit trail of all vault operations

## Technical Architecture

### Data Structures

**Vault Record**
- Owner principal address
- Total locked asset amount
- Current operational status
- Last owner activity timestamp
- Inactivity threshold duration
- Activation timestamp
- Grace period duration

**Beneficiary Record**
- Beneficiary principal address
- Allocated share percentage
- Claimed status flag
- Assigned priority level

### State Management

The contract maintains vault states through distinct phases:
- `active`: Vault operational, owner maintains control
- `pending-activation`: Inactivity threshold reached, grace period active
- `activated`: Distribution available, beneficiaries can claim
- `completed`: All distributions claimed, vault closed
- `cancelled`: Owner cancelled pending activation

## Usage Guide

### For Asset Owners

1. **Initialize Your Vault**
   ```clarity
   (create-vault u5256000 u144) ;; 5256000 blocks (~10 years), 144 blocks grace period
   ```

2. **Fund the Vault**
   ```clarity
   (deposit-assets u1000000) ;; Lock 1,000,000 microSTX
   ```

3. **Register Beneficiaries**
   ```clarity
   (add-beneficiary 'SP2... u5000 u1) ;; 50% share, priority 1
   (add-beneficiary 'SP3... u3000 u1) ;; 30% share, priority 1
   (add-beneficiary 'SP4... u2000 u2) ;; 20% share, priority 2
   ```

4. **Maintain Activity**
   ```clarity
   (record-heartbeat) ;; Reset inactivity timer
   ```

### For Beneficiaries

1. **Check Vault Status**
   ```clarity
   (get-vault-info owner-principal)
   ```

2. **Claim Inheritance**
   ```clarity
   (claim-inheritance owner-principal)
   ```

3. **Verify Distribution**
   ```clarity
   (get-beneficiary-allocation owner-principal tx-sender)
   ```

## Configuration Parameters

| Parameter | Recommended Value | Description |
|-----------|------------------|-------------|
| Inactivity Threshold | 5,256,000 blocks (~10 years) | Time before activation |
| Grace Period | 144 blocks (~1 day) | Cancellation window |
| Minimum Share | 100 (1%) | Smallest beneficiary allocation |
| Maximum Beneficiaries | 20 | Per vault limit |

## Security Considerations

- **Private Key Management**: Owner must secure private keys; loss prevents vault cancellation
- **Beneficiary Verification**: Confirm beneficiary addresses before registration
- **Distribution Testing**: Use testnet for validation before mainnet deployment
- **Inactivity Calibration**: Set realistic thresholds considering block production rates
- **Grace Period Buffer**: Allow sufficient time for owner response to false activations

## Development & Testing

### Prerequisites
- Clarinet CLI installed
- Node.js 16+ for testing framework
- Stacks wallet for testnet interaction

### Commands

```bash
# Validate contract syntax
clarinet check

# Run test suite
npm test

# Interactive console
clarinet console

# Deploy to testnet
clarinet deploy --testnet
```

## Contract Specifications

- **Language**: Clarity
- **Network**: Stacks Blockchain
- **Token Standard**: STX (native)
- **Block Time**: ~10 minutes average
- **Finality**: Bitcoin-anchored

## Limitations

- Currently supports STX tokens only (no SIP-010 tokens)
- No oracle integration for external death verification
- Cannot modify vault after activation begins
- Beneficiary must initiate claim transactions
- No automatic push-based distributions

## Future Enhancements

- Multi-asset support (fungible and non-fungible tokens)
- Oracle integration for real-world event triggers
- Recurring distribution schedules
- Conditional logic based on beneficiary age or milestones
- Multi-signature approval requirements
- Encrypted metadata for private instructions

## License

MIT License - See LICENSE file for details

## Support

For questions, issues, or contributions, please refer to the project repository or contact the development team.
