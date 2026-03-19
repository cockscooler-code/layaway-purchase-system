
## Overview

This smart contract system allows buyers to reserve items by making incremental payments until the full amount is paid. Funds are held securely in the contract and released to the seller only after complete payment. If a buyer defaults, the seller can reclaim the item and retain partial payments as compensation.

## Core Features

### For Buyers
- Reserve items with an initial deposit
- Make flexible installment payments on your schedule
- Cancel agreements within allowed timeframe for partial refund
- Automatic item release upon final payment completion

### For Sellers
- Create layaway plans with custom terms (duration, installments, deposit)
- Receive guaranteed funds held in escrow
- Automatic payment release when buyer completes all installments
- Protection against buyer default with retention of partial payments

### System Capabilities
- Multiple concurrent layaway agreements
- Payment tracking and schedule management
- Configurable payment deadlines and penalties
- Transparent agreement status for all participants

## Contract Functions

### Seller Functions
- `create-layaway-plan` - List an item with payment terms
- `cancel-plan-by-seller` - Cancel unfunded plan
- `claim-defaulted-plan` - Reclaim item after buyer default
- `finalize-completed-plan` - Receive full payment after completion

### Buyer Functions
- `start-layaway-purchase` - Begin purchase with initial deposit
- `make-payment` - Submit installment payment
- `cancel-purchase` - Exit agreement (with penalties)
- `complete-purchase` - Finalize purchase after full payment

### Query Functions
- `get-plan-details` - View plan terms and status
- `get-purchase-details` - View active purchase information
- `get-payment-history` - Track all payments made
- `calculate-refund-amount` - Estimate cancellation refund

## Technical Specifications

**Language**: Clarity  
**Platform**: Stacks Blockchain  
**Development Tool**: Clarinet  

## Configuration

Payment schedules, deposit requirements, and deadline policies are configurable per plan. Sellers set terms when creating plans, and buyers agree by initiating purchase.

## Getting Started

```bash
# Check contract syntax
clarinet check

# Run test suite
clarinet test

# Launch Clarinet console
clarinet console
```

## Security

- Funds locked in contract until conditions met
- No external dependencies or cross-contract calls
- All state changes validated and atomic
- Automatic enforcement of payment schedules

## License

MIT License
