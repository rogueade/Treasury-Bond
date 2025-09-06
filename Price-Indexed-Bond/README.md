# Inflation-Indexed Bond Smart Contract

A comprehensive implementation of Treasury Inflation-Protected Securities (TIPS) style bonds on the Stacks blockchain using Clarity smart contract language.

## Overview

This smart contract enables the creation and management of inflation-protected bonds that automatically adjust their value based on Consumer Price Index (CPI) data. The bonds provide protection against inflation by adjusting both principal and interest payments according to real-time inflation data provided by authorized oracles.

## Features

### Core Functionality
- **Bond Issuance**: Create inflation-protected bonds with customizable terms
- **Inflation Adjustment**: Automatic principal adjustment based on CPI data
- **Coupon Payments**: Regular interest payments adjusted for inflation
- **Bond Transfers**: Fractional or full bond ownership transfers
- **Maturity Redemption**: Full bond redemption at maturity with inflation adjustments

### Security Features
- **Oracle Authorization**: Only whitelisted oracles can update CPI data
- **Input Validation**: Comprehensive validation of all user inputs
- **Emergency Controls**: Contract pause/unpause functionality
- **Owner-Only Functions**: Administrative functions restricted to contract owner

### Financial Features
- **Proportional Ownership**: Support for fractional bond holdings
- **Real-Time Valuation**: Current bond value calculation with inflation adjustments
- **Accrued Interest Tracking**: Continuous interest accrual calculation
- **Treasury Management**: Automated fund management and balance tracking

## Contract Architecture

### Data Structures

#### Bond Structure
```clarity
{
  issuer: principal,
  holder: principal,
  principal-amount: uint,
  coupon-rate: uint,
  issue-block: uint,
  maturity-block: uint,
  issue-cpi: uint,
  redeemed: bool,
  last-coupon-block: uint,
  accrued-interest: uint
}
```

#### CPI Data Structure
```clarity
{
  cpi-value: uint,
  timestamp: uint,
  reporter: principal
}
```

### Key Constants
- `min-bond-amount`: Minimum bond principal (default: 1,000,000 microSTX)
- `max-maturity-period`: Maximum maturity period (default: 10 years in blocks)
- `base-cpi`: Base CPI value (scaled by 1,000,000)

## Public Functions

### Bond Operations

#### `issue-bond`
```clarity
(issue-bond (principal-amount uint) (coupon-rate uint) (maturity-blocks uint))
```
Creates a new inflation-indexed bond.

**Parameters:**
- `principal-amount`: Bond principal in microSTX (minimum 1 STX)
- `coupon-rate`: Annual coupon rate scaled by 10,000 (e.g., 250 = 2.5%)
- `maturity-blocks`: Bond maturity period in blocks

**Returns:** Bond ID

**Requirements:**
- Principal amount >= minimum bond amount
- Coupon rate > 0 and <= 20%
- Maturity period <= maximum allowed
- Sufficient STX balance for principal

#### `transfer-bond`
```clarity
(transfer-bond (bond-id uint) (recipient principal) (amount uint))
```
Transfers bond ownership (full or partial).

**Parameters:**
- `bond-id`: ID of the bond to transfer
- `recipient`: Address receiving the bond
- `amount`: Amount of bond principal to transfer

**Requirements:**
- Valid bond ID and recipient address
- Sufficient bond balance
- Bond not redeemed

#### `claim-coupon`
```clarity
(claim-coupon (bond-id uint))
```
Claims accrued coupon payments for a bond.

**Parameters:**
- `bond-id`: ID of the bond to claim coupons for

**Returns:** Coupon payment amount

**Requirements:**
- Valid bond ownership
- Bond not matured or redeemed
- Positive accrued interest

#### `redeem-bond`
```clarity
(redeem-bond (bond-id uint))
```
Redeems a matured bond for principal plus final coupon.

**Parameters:**
- `bond-id`: ID of the bond to redeem

**Returns:** Total redemption amount

**Requirements:**
- Bond has reached maturity
- Valid bond ownership
- Bond not already redeemed

### Oracle Management

#### `add-oracle`
```clarity
(add-oracle (oracle principal))
```
Adds an authorized oracle for CPI updates.

**Parameters:**
- `oracle`: Address of the oracle to authorize

**Requirements:**
- Contract owner only
- Valid principal address

#### `remove-oracle`
```clarity
(remove-oracle (oracle principal))
```
Removes oracle authorization.

**Parameters:**
- `oracle`: Address of the oracle to remove

**Requirements:**
- Contract owner only

#### `update-cpi`
```clarity
(update-cpi (cpi-value uint))
```
Updates the current CPI value.

**Parameters:**
- `cpi-value`: New CPI value (scaled by 1,000,000)

**Requirements:**
- Authorized oracle only
- Valid CPI value (> 0)
- Contract not paused

### Administrative Functions

#### `pause-contract` / `unpause-contract`
```clarity
(pause-contract)
(unpause-contract)
```
Pauses or unpauses all contract operations.

**Requirements:**
- Contract owner only

#### `update-min-bond-amount`
```clarity
(update-min-bond-amount (new-amount uint))
```
Updates the minimum bond issuance amount.

**Parameters:**
- `new-amount`: New minimum amount in microSTX

**Requirements:**
- Contract owner only
- Amount > 0

#### `emergency-withdraw`
```clarity
(emergency-withdraw (amount uint))
```
Emergency withdrawal of treasury funds.

**Parameters:**
- `amount`: Amount to withdraw in microSTX

**Requirements:**
- Contract owner only
- Amount <= treasury balance

## Read-Only Functions

### Bond Information

#### `get-bond`
```clarity
(get-bond (bond-id uint))
```
Returns complete bond information.

#### `get-bond-balance`
```clarity
(get-bond-balance (owner principal) (bond-id uint))
```
Returns bond balance for a specific owner.

#### `get-bond-value`
```clarity
(get-bond-value (bond-id uint))
```
Returns current inflation-adjusted bond value.

#### `calculate-accrued-interest`
```clarity
(calculate-accrued-interest (bond-id uint))
```
Returns accrued interest since last coupon payment.

#### `is-bond-mature`
```clarity
(is-bond-mature (bond-id uint))
```
Returns whether a bond has reached maturity.

### System Information

#### `get-current-cpi`
```clarity
(get-current-cpi)
```
Returns the latest CPI value.

#### `get-treasury-balance`
```clarity
(get-treasury-balance)
```
Returns current treasury balance.

#### `get-contract-info`
```clarity
(get-contract-info)
```
Returns general contract information including owner, pause status, and configuration.

## Error Codes

| Code | Error | Description |
|------|-------|-------------|
| 100 | ERR-OWNER-ONLY | Function restricted to contract owner |
| 101 | ERR-NOT-AUTHORIZED | Caller not authorized for this operation |
| 102 | ERR-BOND-NOT-FOUND | Bond ID does not exist |
| 103 | ERR-BOND-MATURED | Bond has already matured |
| 104 | ERR-BOND-NOT-MATURED | Bond has not yet matured |
| 105 | ERR-INSUFFICIENT-FUNDS | Insufficient balance for operation |
| 106 | ERR-INVALID-AMOUNT | Invalid amount parameter |
| 107 | ERR-INVALID-PARAMETERS | Invalid function parameters |
| 108 | ERR-BOND-ALREADY-REDEEMED | Bond has already been redeemed |
| 109 | ERR-ORACLE-NOT-FOUND | No CPI data available |
| 110 | ERR-STALE-DATA | CPI data is too old |
| 111 | ERR-INVALID-CPI | Invalid CPI value |
| 112 | ERR-INVALID-PRINCIPAL | Invalid principal address |
| 113 | ERR-INVALID-BOND-ID | Invalid bond ID |

## Usage Examples

### Issuing a Bond
```clarity
;; Issue a 5 STX bond with 3% annual coupon, maturing in 1 year
(contract-call? .bond-contract issue-bond u5000000 u300 u52560)
```

### Transferring Bond Ownership
```clarity
;; Transfer half of bond #1 to another user
(contract-call? .bond-contract transfer-bond u1 'SP1234567890ABCDEF u2500000)
```

### Claiming Coupons
```clarity
;; Claim accumulated coupon payments for bond #1
(contract-call? .bond-contract claim-coupon u1)
```

### Redeeming at Maturity
```clarity
;; Redeem bond #1 at maturity
(contract-call? .bond-contract redeem-bond u1)
```

## Deployment Requirements

### Prerequisites
- Stacks blockchain testnet/mainnet access
- Sufficient STX for contract deployment
- Oracle infrastructure for CPI data feeds

### Configuration Steps
1. Deploy the contract to Stacks blockchain
2. Set up authorized oracles using `add-oracle`
3. Configure minimum bond amount if needed
4. Begin CPI data feeds from oracles
5. Contract is ready for bond issuance

## Security Considerations

### Input Validation
- All user inputs are validated for type and range
- Principal addresses checked against burn addresses
- Bond IDs validated against existing bonds

### Access Control
- Oracle functions restricted to whitelisted addresses
- Administrative functions restricted to contract owner
- Emergency pause functionality for critical situations

### Economic Security
- Treasury balance tracking prevents over-spending
- Proportional payments ensure fair distribution
- Inflation adjustments protect against economic fluctuations

## Integration Guidelines

### For DeFi Protocols
- Use read-only functions for bond valuation
- Implement proper error handling for all operations
- Consider bond maturity dates in liquidation logic

### For Oracle Providers
- Ensure CPI data accuracy and timeliness
- Implement redundant data sources
- Monitor for stale data conditions

### For Front-End Applications
- Display inflation-adjusted values to users
- Show maturity dates and coupon schedules
- Implement proper transaction confirmation flows

## Testing

The contract includes comprehensive input validation and error handling. Recommended testing scenarios:

1. **Bond Lifecycle Testing**
   - Issue bonds with various parameters
   - Transfer ownership and verify balances
   - Claim coupons at different intervals
   - Redeem at maturity

2. **Oracle Testing**
   - Add/remove oracle authorization
   - Update CPI data with valid/invalid values
   - Test with stale data conditions

3. **Edge Case Testing**
   - Maximum and minimum parameter values
   - Contract pause/unpause scenarios
   - Emergency withdrawal procedures

4. **Security Testing**
   - Unauthorized access attempts
   - Invalid input handling
   - Reentrancy attack vectors