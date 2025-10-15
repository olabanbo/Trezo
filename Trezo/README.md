# Trezo Smart Contract

A decentralized treasury system for community-driven quest funding built on the Stacks blockchain using Clarity smart contract language.

## Overview

Trezo enables communities to create, fund, and complete quests (projects or initiatives) through a transparent, decentralized funding mechanism. Quest initiators set funding goals, community members donate STX tokens, and upon reaching milestones, funds are distributed to designated payees with a small treasury fee.

## Key Features

- **Quest Creation**: Anyone can initiate quests with custom goals, descriptions, and funding milestones
- **Community Funding**: Transparent donation tracking with support for multiple donors per quest
- **Automated Distribution**: Funds automatically distributed upon milestone completion
- **Refund Mechanism**: Built-in refund system for failed or cancelled quests
- **Treasury Fee**: Configurable percentage fee (default 2.5%) to sustain the platform
- **Time-Bound Quests**: Deadline system to ensure quests don't remain open indefinitely
- **Admin Controls**: Emergency controls and fee adjustment capabilities

## Contract Architecture

### Constants

```clarity
treasury-master         // Contract deployer with admin privileges
err-master-only (u100)  // Admin-only function error
err-quest-unavailable (u101)  // Quest not found
err-forbidden (u102)    // Unauthorized access
err-invalid-input (u103)  // Invalid parameters
err-quest-sealed (u104)  // Quest is closed
err-milestone-unmet (u105)  // Funding goal not reached
err-repeat-donation (u106)  // Duplicate donation attempt
err-treasury-depleted (u107)  // Insufficient contract funds
err-cutoff-reached (u108)  // Quest deadline passed
err-cutoff-pending (u109)  // Deadline not yet reached
err-bad-cutoff (u110)  // Invalid deadline height
```

### Data Structures

#### Quest Record
```clarity
{
  initiator: principal,        // Quest creator
  quest-label: string-ascii,   // Quest title (max 100 chars)
  quest-summary: string-ascii, // Quest description (max 500 chars)
  milestone-value: uint,       // Funding goal in microSTX
  accumulated-value: uint,     // Current funds raised
  cutoff-height: uint,         // Block height deadline
  live-status: bool,           // Whether quest accepts donations
  completed-status: bool,      // Whether quest was successfully funded
  payee: principal             // Recipient of funds upon completion
}
```

#### Donation Record
```clarity
{
  donation-size: uint,    // Amount donated in microSTX
  donation-block: uint    // Block height of donation
}
```

## Core Functions

### Quest Management

#### `initiate-quest`
Creates a new quest with specified parameters.

**Parameters:**
- `quest-label`: (string-ascii 100) - Quest title
- `quest-summary`: (string-ascii 500) - Quest description
- `milestone-value`: uint - Funding goal in microSTX
- `cutoff-height`: uint - Block height deadline
- `payee`: principal - Address to receive funds

**Returns:** Quest ID (uint)

**Requirements:**
- Milestone value must be greater than 0
- Cutoff height must be in the future

**Example:**
```clarity
(initiate-quest 
  "Build Community Garden" 
  "Creating a sustainable community garden space with educational workshops" 
  u1000000000 
  u50000 
  'ST1PQHQKV0RJXZFY1DGX8MNSNYVE3VGZJSRTPGZGM)
```

#### `donate-to-quest`
Contribute STX tokens to an active quest.

**Parameters:**
- `quest-id`: uint - Target quest identifier
- `amount`: uint - Donation amount in microSTX

**Requirements:**
- Quest must be active (live-status: true)
- Quest deadline must not have passed
- Amount must be greater than 0

**Example:**
```clarity
(donate-to-quest u1 u50000000)  ;; Donate 50 STX
```

#### `complete-quest`
Finalize a quest and distribute funds once the milestone is reached.

**Parameters:**
- `quest-id`: uint - Quest to complete

**Authorization:** Quest initiator or treasury master

**Requirements:**
- Quest must be active
- Accumulated funds must meet or exceed milestone value

**Distribution:**
- Payee receives: `accumulated-value - treasury-cut`
- Treasury receives: `accumulated-value * treasury-cut / 10000`

**Example:**
```clarity
(complete-quest u1)
```

#### `terminate-quest`
Cancel an active quest without completing it.

**Parameters:**
- `quest-id`: uint - Quest to terminate

**Authorization:** Quest initiator or treasury master

**Requirements:**
- Quest must be active
- Quest must not be completed

**Example:**
```clarity
(terminate-quest u1)
```

### Refund Management

#### `distribute-refunds`
Process refunds for all donors of a failed/cancelled quest.

**Parameters:**
- `quest-id`: uint - Quest to refund

**Authorization:** Quest initiator or treasury master

**Requirements:**
- Quest must be inactive
- Quest must not be completed
- Either deadline passed OR milestone not met

**Example:**
```clarity
(distribute-refunds u1)
```

#### `retrieve-donation`
Individual donor withdraws their contribution from a failed quest.

**Parameters:**
- `quest-id`: uint - Quest to withdraw from

**Requirements:**
- Quest must be inactive and not completed
- Caller must have donated to the quest

**Example:**
```clarity
(retrieve-donation u1)
```

### Read-Only Functions

#### `fetch-quest`
Retrieve complete quest information.
```clarity
(fetch-quest u1)
```

#### `fetch-donation`
Get donation details for a specific donor.
```clarity
(fetch-donation u1 'ST1PQHQKV0RJXZFY1DGX8MNSNYVE3VGZJSRTPGZGM)
```

#### `fetch-donor-total`
Get total amount donated by a donor to a quest.
```clarity
(fetch-donor-total u1 'ST1PQHQKV0RJXZFY1DGX8MNSNYVE3VGZJSRTPGZGM)
```

#### `fetch-quest-donors`
List all donors for a quest (max 100).
```clarity
(fetch-quest-donors u1)
```

#### `fetch-quest-sequence`
Get the next quest ID to be assigned.
```clarity
(fetch-quest-sequence)
```

#### `fetch-treasury-cut`
Get current treasury fee in basis points.
```clarity
(fetch-treasury-cut)  ;; Returns u250 (2.5%)
```

#### `verify-quest-expired`
Check if quest deadline has passed.
```clarity
(verify-quest-expired u1)
```

#### `compute-treasury-cut`
Calculate treasury fee for a given amount.
```clarity
(compute-treasury-cut u1000000)  ;; Returns 25000 (2.5% of 1M)
```

### Admin Functions

#### `modify-treasury-cut`
Update the treasury fee percentage.

**Parameters:**
- `new-cut`: uint - New fee in basis points (max 1000 = 10%)

**Authorization:** Treasury master only

**Example:**
```clarity
(modify-treasury-cut u300)  ;; Set to 3%
```

#### `emergency-seal-quest`
Immediately close a quest in emergency situations.

**Parameters:**
- `quest-id`: uint - Quest to seal

**Authorization:** Treasury master only

**Example:**
```clarity
(emergency-seal-quest u1)
```

## Usage Examples

### Complete Quest Lifecycle

```clarity
;; 1. Create a quest
(initiate-quest 
  "DeFi Education Series" 
  "10-week course on blockchain and DeFi fundamentals" 
  u5000000000  ;; 5000 STX goal
  u52000       ;; Deadline at block 52000
  'ST1TEACHER123)

;; Returns: (ok u1)

;; 2. Community members donate
(donate-to-quest u1 u1000000000)  ;; Donor 1: 1000 STX
(donate-to-quest u1 u2000000000)  ;; Donor 2: 2000 STX
(donate-to-quest u1 u2500000000)  ;; Donor 3: 2500 STX

;; 3. Check quest status
(fetch-quest u1)
;; Shows accumulated-value: u5500000000

;; 4. Complete the quest (milestone reached)
(complete-quest u1)
;; Distributes:
;; - Teacher receives: 5,362,500,000 microSTX (99.75%)
;; - Treasury receives: 137,500,000 microSTX (2.5%)
```

### Failed Quest with Refunds

```clarity
;; 1. Create quest
(initiate-quest 
  "Art Exhibition" 
  "Community art showcase" 
  u3000000000 
  u51000 
  'ST1ARTIST456)

;; 2. Partial funding
(donate-to-quest u2 u500000000)
(donate-to-quest u2 u800000000)
;; Total: 1,300,000,000 (< 3,000,000,000 goal)

;; 3. Deadline passes (block height > 51000)

;; 4. Quest initiator cancels
(terminate-quest u2)

;; 5. Distribute refunds
(distribute-refunds u2)
;; All donors receive their full contributions back
```

## Security Considerations

### Access Control
- Only quest initiators or treasury master can complete/terminate quests
- Only treasury master can modify fees or emergency-seal quests
- Donors can only retrieve their own donations

### Fund Safety
- All donated funds held by contract until completion or refund
- Refunds available for failed/cancelled quests
- Donor tracking prevents double-spending

### Time Management
- Quests must have future deadlines
- Expired quests cannot accept new donations
- Refunds only available after appropriate conditions met

### Limitations
- Maximum 100 donors per quest (list size limit)
- Maximum treasury fee: 10% (1000 basis points)
- Quest labels: 100 characters
- Quest summaries: 500 characters

## Fee Structure

Default treasury cut: **2.5%** (250 basis points)

This fee supports platform maintenance and development. The treasury master can adjust this fee up to a maximum of 10%.

**Fee Calculation:**
```
Treasury Fee = (Accumulated Value × Treasury Cut) / 10000
Payee Amount = Accumulated Value - Treasury Fee
```

## Best Practices

### For Quest Initiators
1. Set realistic milestone values and deadlines
2. Provide clear, detailed quest descriptions
3. Monitor quest progress regularly
4. Complete quests promptly when milestones are reached
5. Communicate with donors about quest status

### For Donors
1. Review quest details before donating
2. Check quest deadline and progress
3. Understand that donations are locked until completion or cancellation
4. Track your donations using read-only functions
5. Withdraw refunds promptly from failed quests

### For Treasury Master
1. Use admin functions sparingly and transparently
2. Only emergency-seal quests in genuine emergencies
3. Communicate fee changes to the community
4. Monitor platform for suspicious activity

## Development & Testing

### Prerequisites
- Stacks blockchain node or testnet access
- Clarity CLI tools
- Understanding of Clarity language

### Deployment
1. Deploy contract to Stacks blockchain
2. Contract deployer becomes treasury master
3. Initial treasury cut set to 250 basis points (2.5%)
4. Quest sequence starts at u1

### Testing Checklist
- [ ] Quest creation with valid parameters
- [ ] Quest creation with invalid parameters (should fail)
- [ ] Donations to active quests
- [ ] Donations to inactive/expired quests (should fail)
- [ ] Quest completion with sufficient funds
- [ ] Quest completion with insufficient funds (should fail)
- [ ] Quest termination and refund distribution
- [ ] Individual donation retrieval
- [ ] Treasury cut calculation accuracy
- [ ] Access control enforcement
- [ ] Maximum donor limit handling