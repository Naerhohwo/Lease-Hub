# Machinery Lease Hub Smart Contract

A decentralized smart contract built on Stacks (Clarity) that facilitates the leasing of specialized manufacturing equipment between asset owners and lessees. The contract acts as a neutral third-party escrow agent, managing security deposits, lease terms, and equipment availability.

## Overview

The Machinery Lease Hub enables:
- **Asset Owners** to register and list their manufacturing equipment for lease
- **Lessees** to request and enter into lease agreements
- **Automated Escrow** for security deposits held by the contract
- **Transparent Lease Lifecycle** from initiation to conclusion

## Features

### For Asset Owners
- Register new machinery with custom descriptions and security deposit requirements
- Accept or initiate lease agreements with potential lessees
- Activate leases once deposits are secured
- Conclude leases and automatically return security deposits
- Monitor asset availability and lease status

### For Lessees
- Browse and request leases for available machinery
- Pay security deposits with STX tokens
- Receive automated deposit returns upon lease conclusion
- Clear audit trail of all transactions

### Contract Features
- **Escrow Protection**: Security deposits held by the contract, not by individual parties
- **Burn Block-based Timing**: Lease durations measured in Bitcoin block heights for precision
- **State Management**: Complete tracking of asset availability and lease status
- **Error Handling**: Comprehensive error codes for debugging and user feedback

## Contract Architecture

### Data Structures

#### Assets Map
```clarity
{
  owner: principal,              ;; Asset owner's wallet address
  description: (string-ascii 128),  ;; Equipment description
  is-available: bool,            ;; Availability status
  security-deposit-stx: uint     ;; Required deposit in STX
}
```

#### Leases Map
```clarity
{
  lessee: principal,             ;; Lessee's wallet address
  lease-start-burn-height: uint, ;; Lease start block height
  lease-end-burn-height: uint,   ;; Lease end block height
  is-deposit-paid: bool,         ;; Deposit payment status
  is-active: bool,               ;; Lease active status
  is-concluded: bool             ;; Lease completion status
}
```

## Public Functions

### Asset Registration

#### `register-asset`
Allows an asset owner to register a new piece of machinery in the hub.

**Parameters:**
- `description` (string-ascii 128): Description of the equipment
- `security-deposit-stx` (uint): Required security deposit amount in STX

**Returns:** `(ok asset-id)` or error

**Example:**
```clarity
(contract-call? .machinery-lease-hub register-asset
  "Industrial CNC Machine - Model X2000"
  u50000)  ;; 50,000 STX deposit required
```

### Lease Management

#### `request-lease`
A lessee initiates a lease request for an available asset.

**Parameters:**
- `asset-id` (uint): ID of the asset to lease
- `lease-duration-blocks` (uint): Duration in Bitcoin blocks (approximately 10 minutes per block)

**Returns:** `(ok true)` or error

**Errors:**
- `ERR_ASSET_NOT_FOUND` (401): Asset doesn't exist
- `ERR_ASSET_NOT_AVAILABLE` (402): Asset already leased
- `ERR_INVALID_LEASE_TERMS` (409): Invalid duration

**Example:**
```clarity
(contract-call? .machinery-lease-hub request-lease
  u1
  u52596)  ;; ~1 month lease (52,596 blocks ≈ 365 days)
```

#### `pay-security-deposit`
The lessee pays the required security deposit, which is held in escrow by the contract.

**Parameters:**
- `asset-id` (uint): Asset ID for deposit payment

**Returns:** `(ok true)` or error

**Errors:**
- `ERR_ASSET_NOT_FOUND` (401): Asset doesn't exist
- `ERR_LEASE_NOT_FOUND` (404): No lease agreement found
- `ERR_NOT_LESSEE` (405): Caller is not the lessee
- `ERR_DEPOSIT_ALREADY_PAID` (407): Deposit already paid
- `ERR_TRANSFER_FAILED` (410): STX transfer failed

**Example:**
```clarity
(contract-call? .machinery-lease-hub pay-security-deposit u1)
```

#### `activate-lease`
The asset owner confirms and activates the lease after deposit is secured.

**Parameters:**
- `asset-id` (uint): Asset ID to activate

**Returns:** `(ok true)` or error

**Errors:**
- `ERR_LEASE_NOT_FOUND` (404): Lease doesn't exist
- `ERR_UNAUTHORIZED` (400): Caller is not asset owner
- `ERR_INSUFFICIENT_DEPOSIT` (403): Deposit not paid
- `ERR_LEASE_ALREADY_ACTIVE` (408): Lease already active

**Example:**
```clarity
(contract-call? .machinery-lease-hub activate-lease u1)
```

#### `conclude-lease-and-return-deposit`
The asset owner concludes the lease and triggers automatic return of the security deposit to the lessee.

**Parameters:**
- `asset-id` (uint): Asset ID to conclude

**Returns:** `(ok true)` or error

**Errors:**
- `ERR_ASSET_NOT_FOUND` (401): Asset doesn't exist
- `ERR_LEASE_NOT_FOUND` (404): Lease doesn't exist
- `ERR_UNAUTHORIZED` (400): Caller is not asset owner
- `ERR_LEASE_NOT_ACTIVE` (406): Lease not active
- `ERR_TRANSFER_FAILED` (410): Deposit return failed

**Example:**
```clarity
(contract-call? .machinery-lease-hub conclude-lease-and-return-deposit u1)
```

## Read-Only Functions

#### `get-asset-info`
Retrieves complete information about a specific asset.

**Parameters:**
- `asset-id` (uint): Asset ID to query

**Returns:** Asset details or none

**Example:**
```clarity
(contract-call? .machinery-lease-hub get-asset-info u1)
```

#### `get-lease-info`
Retrieves complete information about a specific lease agreement.

**Parameters:**
- `asset-id` (uint): Asset ID to query

**Returns:** Lease details or none

**Example:**
```clarity
(contract-call? .machinery-lease-hub get-lease-info u1)
```

## Error Codes Reference

| Code | Constant | Description |
|------|----------|-------------|
| 400 | ERR_UNAUTHORIZED | Caller lacks required permissions |
| 401 | ERR_ASSET_NOT_FOUND | Asset ID doesn't exist |
| 402 | ERR_ASSET_NOT_AVAILABLE | Asset not available for lease |
| 403 | ERR_INSUFFICIENT_DEPOSIT | Security deposit not paid |
| 404 | ERR_LEASE_NOT_FOUND | Lease agreement not found |
| 405 | ERR_NOT_LESSEE | Caller is not the lessee |
| 406 | ERR_LEASE_NOT_ACTIVE | Lease is not currently active |
| 407 | ERR_DEPOSIT_ALREADY_PAID | Deposit already submitted |
| 408 | ERR_LEASE_ALREADY_ACTIVE | Lease already in active state |
| 409 | ERR_INVALID_LEASE_TERMS | Invalid lease duration |
| 410 | ERR_TRANSFER_FAILED | STX transfer operation failed |

## Workflow Example

### Complete Lease Lifecycle

1. **Owner Registers Asset**
   ```clarity
   (register-asset "CNC Machine XYZ" u50000)
   ;; Returns: (ok u1) - Asset ID 1 created
   ```

2. **Lessee Requests Lease**
   ```clarity
   (request-lease u1 u52596)  ;; 1 month lease
   ;; Returns: (ok true)
   ;; Asset marked as unavailable
   ```

3. **Lessee Pays Deposit**
   ```clarity
   (pay-security-deposit u1)
   ;; Returns: (ok true)
   ;; 50,000 STX transferred to contract escrow
   ```

4. **Owner Activates Lease**
   ```clarity
   (activate-lease u1)
   ;; Returns: (ok true)
   ;; Lease officially begins at current block height
   ```

5. **After Lease Term - Owner Concludes**
   ```clarity
   (conclude-lease-and-return-deposit u1)
   ;; Returns: (ok true)
   ;; 50,000 STX returned to lessee
   ;; Asset marked as available again
   ```

## Key Design Decisions

### Escrow Model
The contract holds security deposits in escrow, protecting both parties. Only the contract (as third-party) can release funds upon lease conclusion.

### Block Height Timing
Lease durations are measured in Bitcoin burn blocks for precision and to avoid clock synchronization issues. One block ≈ 10 minutes.

### State Machines
Each asset and lease maintains clear state transitions:
- Assets: available → unavailable → available
- Leases: pending → active → concluded

### Authorization
- Only asset owners can activate leases and conclude them
- Only lessees can pay deposits for their leases
- Only the contract can move funds between parties

## Security Considerations

- **No Reentrancy Risk**: All state updates occur before fund transfers
- **Escrow Protection**: Deposits cannot be accessed by either party independently
- **Role-Based Access**: Functions enforce proper authorization checks
- **Transfer Validation**: All STX transfers are validated and wrapped with error handling

## Installation & Testing

### Prerequisites
- Clarinet 0.31.1 or higher
- Stacks testnet or devnet setup

### Validation
```bash
clarinet check
```

### Running Tests
```bash
clarinet test
```

### Deployment
```bash
clarinet deploy
```

## Gas Optimization

- Efficient map-based storage for O(1) lookups
- Minimal state mutations per transaction
- No unnecessary loops or recursion
- Optimized merge operations for partial updates

## Future Enhancements

- Multi-asset lease agreements
- Automated lease renewal options
- Penalty and late fees for damaged equipment
- Reputation system for owners and lessees
- Integration with STX token standards (SIP-010)
- Dynamic security deposit calculations based on lease duration
- Admin governance for parameter adjustments

## License

This contract is provided as-is for educational and commercial use on the Stacks blockchain.

## Support

For issues, questions, or contributions, please open an issue or pull request in the project repository.

---

**Version:** 1.0.0  
**Last Updated:** October 2024  
**Clarity Version:** 0.31.1