# PayrollChain - Bitcoin-denominated Salary Conversion Service

A comprehensive smart contract built on the Stacks blockchain for managing employee payroll with Bitcoin-denominated salaries that are converted and paid in STX tokens.

## Overview

PayrollChain enables organizations to manage their payroll operations on-chain with salaries denominated in Bitcoin (satoshis) but paid in STX at configurable exchange rates. The contract includes advanced features for employee management, bonus tracking, department budgeting, and payment history.

## Key Features

### Employee Management
- Add and manage employees with Bitcoin-denominated salaries
- Track employees by department
- Monitor employee tenure and payment history
- Activate/deactivate employee status
- Transfer employees between departments
- Update salary amounts

### Payment System
- Convert BTC-denominated salaries to STX automatically
- Configurable payment periods to prevent duplicate payments
- Process individual or batch payments (up to 20 employees)
- Track total earnings and payment count per employee
- Emergency pause functionality for security

### Bonus System
- Add performance bonuses to employee accounts
- Bonuses paid alongside regular salary
- Track pending and total bonuses per employee
- Bonuses denominated in satoshis like base salary

### Department Management
- Organize employees by department
- Track department budgets and spending
- Monitor employee count per department
- Transfer employees between departments

### Access Control
- Owner-only administrative functions
- Authorized manager system for delegated operations
- Multi-tier permission structure

### Analytics and Reporting
- Complete payment history with timestamps
- Rate change tracking
- Contract-wide statistics
- Employee tenure calculation
- Payment eligibility checking
- Next payment estimation

## Data Structure

### Employee Record
```clarity
{
  btc-salary: uint,        // Salary in satoshis
  active: bool,            // Employment status
  last-payment: uint,      // Last payment block height
  department: string,      // Department name
  start-block: uint,       // Employment start block
  total-earned: uint,      // Cumulative earnings in STX
  payment-count: uint      // Number of payments received
}
```

### Payment Record
```clarity
{
  amount-stx: uint,        // Payment amount in STX
  btc-rate: uint,          // Exchange rate used
  timestamp: uint,         // Payment block height
  payment-type: string     // "salary" or "salary+bonus"
}
```

## Core Functions

### Administrative Functions

**add-manager**
```clarity
(add-manager (manager principal))
```
Grants manager permissions to a principal. Owner only.

**remove-manager**
```clarity
(remove-manager (manager principal))
```
Revokes manager permissions. Owner only.

**toggle-emergency-pause**
```clarity
(toggle-emergency-pause)
```
Enables or disables emergency pause to halt all payments. Owner only.

**update-payment-period**
```clarity
(update-payment-period (new-period uint))
```
Sets the minimum blocks between payments. Owner only.

**update-btc-rate**
```clarity
(update-btc-rate (new-rate uint))
```
Updates the BTC to STX conversion rate and records change in history. Owner only.

### Employee Management Functions

**add-employee**
```clarity
(add-employee (employee principal) (btc-salary uint) (department string))
```
Adds a new employee with specified salary and department. Owner or manager.

**update-employee-salary**
```clarity
(update-employee-salary (employee principal) (new-btc-salary uint))
```
Modifies an employee's base salary. Owner or manager.

**transfer-employee**
```clarity
(transfer-employee (employee principal) (new-department string))
```
Moves an employee to a different department. Owner or manager.

**deactivate-employee**
```clarity
(deactivate-employee (employee principal))
```
Marks an employee as inactive, preventing payments. Owner or manager.

**reactivate-employee**
```clarity
(reactivate-employee (employee principal))
```
Reactivates an inactive employee. Owner or manager.

### Bonus Functions

**add-bonus**
```clarity
(add-bonus (employee principal) (bonus-sats uint))
```
Adds a bonus amount in satoshis to an employee's pending bonus. Owner or manager.

### Payment Functions

**pay-employee**
```clarity
(pay-employee (employee principal))
```
Processes payment for a single employee, including any pending bonuses. Owner or manager.

Returns:
```clarity
{
  payment-id: uint,
  amount: uint,           // Total STX paid
  base-salary: uint,      // Base salary portion
  bonus: uint             // Bonus portion
}
```

**pay-multiple-employees**
```clarity
(pay-multiple-employees (employees-list (list 20 principal)))
```
Batch processes payments for up to 20 employees. Owner or manager.

### Fund Management

**fund-contract**
```clarity
(fund-contract (amount uint))
```
Deposits STX into the contract for payroll funding. Any principal.

**withdraw-funds**
```clarity
(withdraw-funds (amount uint))
```
Withdraws STX from the contract balance. Owner only.

### Read-Only Functions

**get-employee**
```clarity
(get-employee (employee principal))
```
Returns complete employee record.

**get-employee-details**
```clarity
(get-employee-details (employee principal))
```
Returns employee information with bonus details.

**get-btc-rate**
```clarity
(get-btc-rate)
```
Returns current BTC to STX conversion rate.

**get-contract-stats**
```clarity
(get-contract-stats)
```
Returns comprehensive contract statistics including total employees, total paid, current rate, pause status, and balance.

**calculate-stx-salary**
```clarity
(calculate-stx-salary (btc-sats uint))
```
Converts a BTC amount in satoshis to STX at current rate.

**can-receive-payment**
```clarity
(can-receive-payment (employee principal))
```
Checks if an employee is eligible for payment based on payment period.

Returns:
```clarity
{
  eligible: bool,
  blocks-remaining: uint
}
```

**get-department-info**
```clarity
(get-department-info (department string))
```
Returns department budget information and employee count.

**get-employee-tenure**
```clarity
(get-employee-tenure (employee principal))
```
Calculates employment duration in blocks.

**estimate-next-payment**
```clarity
(estimate-next-payment (employee principal))
```
Calculates the expected next payment including pending bonuses.

**get-payment-record**
```clarity
(get-payment-record (employee principal) (payment-id uint))
```
Retrieves a specific payment record.

**is-owner**
```clarity
(is-owner)
```
Checks if caller is contract owner.

**is-manager**
```clarity
(is-manager)
```
Checks if caller is owner or authorized manager.

## Error Codes

- `u100` - ERR_OWNER_ONLY: Action requires contract owner
- `u101` - ERR_NOT_FOUND: Employee or record not found
- `u102` - ERR_ALREADY_EXISTS: Employee already exists
- `u103` - ERR_INSUFFICIENT_BALANCE: Insufficient contract balance
- `u104` - ERR_INVALID_AMOUNT: Invalid amount provided
- `u105` - ERR_UNAUTHORIZED: Caller lacks required permissions
- `u106` - ERR_PAYMENT_LOCKED: Payment period not elapsed or emergency pause active
- `u107` - ERR_BONUS_LIMIT: Bonus exceeds allowed limit
- `u108` - ERR_INVALID_PERIOD: Invalid payment period specified

## Usage Example

### Setup
```clarity
;; Deploy contract
;; Owner is automatically set to deployer

;; Add a manager
(contract-call? .payroll-chain add-manager 'SP2MANAGER...)

;; Set BTC/STX rate (50,000 STX per BTC)
(contract-call? .payroll-chain update-btc-rate u50000)

;; Fund the contract
(contract-call? .payroll-chain fund-contract u10000000)
```

### Adding Employees
```clarity
;; Add employee with 0.5 BTC annual salary (50,000,000 sats)
(contract-call? .payroll-chain add-employee 
  'SP2EMPLOYEE... 
  u50000000 
  "Engineering")
```

### Processing Payments
```clarity
;; Check payment eligibility
(contract-call? .payroll-chain can-receive-payment 'SP2EMPLOYEE...)

;; Pay single employee
(contract-call? .payroll-chain pay-employee 'SP2EMPLOYEE...)

;; Pay multiple employees
(contract-call? .payroll-chain pay-multiple-employees 
  (list 'SP2EMPLOYEE1... 'SP2EMPLOYEE2... 'SP2EMPLOYEE3...))
```

### Adding Bonuses
```clarity
;; Add 0.1 BTC bonus (10,000,000 sats)
(contract-call? .payroll-chain add-bonus 'SP2EMPLOYEE... u10000000)

;; Next payment will include bonus automatically
(contract-call? .payroll-chain pay-employee 'SP2EMPLOYEE...)
```

## Constants

- **Default Payment Period**: 144 blocks (approximately 1 day)
- **Default BTC Rate**: 50,000 STX per BTC
- **Maximum Batch Payment**: 20 employees
- **Satoshis per BTC**: 100,000,000

## Security Considerations

1. **Access Control**: Critical functions restricted to owner or authorized managers
2. **Emergency Pause**: Owner can halt all payments in case of emergency
3. **Payment Period**: Prevents duplicate payments within specified timeframe
4. **Input Validation**: All amounts and addresses validated before processing
5. **Balance Checks**: Contract verifies sufficient balance before transfers

## Best Practices

1. **Rate Updates**: Update BTC/STX rate regularly to reflect market conditions
2. **Fund Management**: Maintain adequate contract balance for upcoming payroll
3. **Payment Periods**: Set appropriate intervals based on payroll schedule (weekly, bi-weekly, monthly)
4. **Department Organization**: Use consistent department naming for accurate tracking
5. **Bonus Timing**: Add bonuses before payment processing to include in next payment
6. **Access Management**: Limit manager permissions to trusted principals only

## Testing

Deploy the contract on testnet and test the following scenarios:

1. Employee lifecycle (add, update, deactivate, reactivate)
2. Payment processing with and without bonuses
3. Rate updates and historical tracking
4. Department transfers and budget tracking
5. Emergency pause functionality
6. Manager permission delegation
7. Batch payment processing

## License

This smart contract is provided as-is for educational and commercial use.