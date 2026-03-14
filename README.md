# MeritSeal

A merit-based acknowledgment system for peer-ratified excellence awards and milestone recognitions, built on the Stacks blockchain using Clarity smart contracts.

## Overview

MeritSeal enables organizations and communities to create award categories, nominate peers for recognition, and collectively ratify those nominations through on-chain voting. Once a configurable number of peer endorsements (ratifications) is reached, the nomination is permanently sealed on-chain as an immutable record of excellence.

The system is fully decentralized: anyone can create awards, anyone can nominate a peer, and anyone can ratify a nomination. Self-nomination and self-ratification are prevented by the contract logic, ensuring that recognition is always peer-driven.

## Features

- **Award Creation**: Define custom award categories with names, descriptions, and configurable ratification thresholds.
- **Peer Nomination**: Nominate any principal for an award. The nominator's endorsement automatically counts as the first ratification.
- **On-Chain Ratification**: Peers vote to endorse nominations. Each principal can only ratify a given nomination once.
- **Automatic Sealing**: When the ratification threshold is met, the nomination is permanently sealed on-chain with a timestamp.
- **Revocation**: Nominators (or the contract admin) can revoke active nominations before they are sealed.
- **Recipient Tracking**: The contract tracks how many sealed awards each recipient has accumulated.
- **Anti-Gaming Protections**: Self-nomination, self-ratification, and duplicate ratification are all prevented at the contract level.

## Architecture

### Constants

| Name | Value | Description |
|------|-------|-------------|
| `CONTRACT_OWNER` | `tx-sender` (deployer) | Admin principal set at deployment |
| `ERR_UNAUTHORIZED` | `u100` | Caller is not authorized |
| `ERR_ALREADY_EXISTS` | `u101` | Resource already exists |
| `ERR_NOT_FOUND` | `u102` | Resource not found |
| `ERR_ALREADY_RATIFIED` | `u103` | Caller already ratified this nomination |
| `ERR_ALREADY_SEALED` | `u104` | Nomination is already sealed |
| `ERR_SELF_NOMINATE` | `u105` | Cannot nominate yourself |
| `ERR_SELF_RATIFY` | `u106` | Cannot ratify your own nomination |
| `ERR_INVALID_THRESHOLD` | `u107` | Threshold must be greater than zero |
| `ERR_NOMINATION_NOT_ACTIVE` | `u108` | Nomination is not in active status |

### Status Codes

| Name | Value | Description |
|------|-------|-------------|
| `STATUS_ACTIVE` | `u1` | Nomination is open for ratification |
| `STATUS_SEALED` | `u2` | Nomination has met its threshold and is permanently sealed |
| `STATUS_REVOKED` | `u3` | Nomination was revoked before being sealed |

### Data Maps

| Map | Key | Description |
|-----|-----|-------------|
| `awards` | `uint` (award ID) | Stores award category metadata (name, description, creator, threshold, creation block) |
| `nominations` | `uint` (nomination ID) | Stores nomination details (award, nominee, nominator, ratification count, status, timestamps) |
| `ratifications` | `{ nomination-id, ratifier }` | Tracks whether a given principal has ratified a specific nomination |
| `recipient-seal-count` | `principal` | Number of sealed awards a recipient has received |
| `award-nomination-count` | `uint` (award ID) | Total nominations submitted for a given award |

## Contract Functions

### Admin Functions

#### `set-default-threshold`

```
(define-public (set-default-threshold (new-threshold uint)) => (response bool uint))
```

Updates the default ratification threshold used when creating awards without specifying a custom threshold. Restricted to the contract owner.

**Parameters:**

| Name | Type | Description |
|------|------|-------------|
| `new-threshold` | `uint` | New default threshold value. Must be greater than zero. |

**Returns:** `(ok true)` on success, or `ERR_UNAUTHORIZED` / `ERR_INVALID_THRESHOLD`.

---

### Award Management

#### `create-award`

```
(define-public (create-award (name (string-ascii 64)) (description (string-ascii 256)) (threshold uint)) => (response uint uint))
```

Creates a new award category. Any principal can create an award. If `threshold` is set to `u0`, the contract's default threshold is used instead.

**Parameters:**

| Name | Type | Description |
|------|------|-------------|
| `name` | `string-ascii 64` | Short name for the award (e.g., "Excellence in Engineering") |
| `description` | `string-ascii 256` | Detailed description of the award criteria |
| `threshold` | `uint` | Number of ratifications required to seal. Pass `u0` to use the default. |

**Returns:** `(ok award-id)` where `award-id` is the newly assigned identifier.

---

### Nomination Functions

#### `nominate`

```
(define-public (nominate (award-id uint) (nominee principal)) => (response uint uint))
```

Nominates a peer for a specific award. The caller (nominator) cannot nominate themselves. The nominator's endorsement automatically counts as the first ratification. If the award's threshold is `u1`, the nomination is immediately sealed.

**Parameters:**

| Name | Type | Description |
|------|------|-------------|
| `award-id` | `uint` | The ID of the award category |
| `nominee` | `principal` | The principal being nominated |

**Returns:** `(ok nomination-id)` on success.

**Errors:**
- `ERR_NOT_FOUND` -- Award does not exist.
- `ERR_SELF_NOMINATE` -- Cannot nominate yourself.

---

#### `ratify`

```
(define-public (ratify (nomination-id uint)) => (response uint uint))
```

Ratifies (endorses) an existing active nomination. Each principal may only ratify a given nomination once. The nominee cannot ratify their own nomination. When the ratification count meets or exceeds the award's threshold, the nomination is automatically sealed.

**Parameters:**

| Name | Type | Description |
|------|------|-------------|
| `nomination-id` | `uint` | The ID of the nomination to ratify |

**Returns:** `(ok nomination-id)` on success.

**Errors:**
- `ERR_NOT_FOUND` -- Nomination does not exist.
- `ERR_NOMINATION_NOT_ACTIVE` -- Nomination is not in active status.
- `ERR_SELF_RATIFY` -- Nominee cannot ratify their own nomination.
- `ERR_ALREADY_RATIFIED` -- Caller has already ratified this nomination.

---

#### `revoke-nomination`

```
(define-public (revoke-nomination (nomination-id uint)) => (response bool uint))
```

Revokes an active nomination. Only the original nominator or the contract owner may revoke a nomination. Sealed nominations cannot be revoked.

**Parameters:**

| Name | Type | Description |
|------|------|-------------|
| `nomination-id` | `uint` | The ID of the nomination to revoke |

**Returns:** `(ok true)` on success.

**Errors:**
- `ERR_NOT_FOUND` -- Nomination does not exist.
- `ERR_NOMINATION_NOT_ACTIVE` -- Nomination is not active (already sealed or revoked).
- `ERR_UNAUTHORIZED` -- Caller is not the nominator or contract owner.

---

### Read-Only Functions

#### `get-award`

```
(define-read-only (get-award (award-id uint)) => (optional { name, description, creator, threshold, created-at }))
```

Returns the full details of an award category, or `none` if the ID does not exist.

---

#### `get-nomination`

```
(define-read-only (get-nomination (nomination-id uint)) => (optional { award-id, nominee, nominator, ratification-count, status, created-at, sealed-at }))
```

Returns the full details of a nomination, or `none` if the ID does not exist.

---

#### `has-ratified`

```
(define-read-only (has-ratified (nomination-id uint) (ratifier principal)) => bool)
```

Returns `true` if the specified principal has ratified the given nomination, `false` otherwise.

---

#### `get-seal-count`

```
(define-read-only (get-seal-count (recipient principal)) => uint)
```

Returns the total number of sealed (completed) awards for a given recipient.

---

#### `get-award-nomination-count`

```
(define-read-only (get-award-nomination-count (award-id uint)) => uint)
```

Returns the total number of nominations submitted for a given award.

---

#### `is-sealed`

```
(define-read-only (is-sealed (nomination-id uint)) => bool)
```

Returns `true` if the nomination has been sealed, `false` if it is active, revoked, or does not exist.

---

#### `get-default-threshold`

```
(define-read-only (get-default-threshold) => uint)
```

Returns the current default ratification threshold.

---

#### `get-total-awards`

```
(define-read-only (get-total-awards) => uint)
```

Returns the total number of award categories created.

---

#### `get-total-nominations`

```
(define-read-only (get-total-nominations) => uint)
```

Returns the total number of nominations created.

## Installation

### Prerequisites

- [Clarinet](https://github.com/hirosystems/clarinet) (v2.0 or later)
- [Stacks CLI](https://docs.stacks.co/) (for mainnet/testnet deployment)

### Project Setup

1. Create a new Clarinet project:

```bash
clarinet new merit-seal
cd merit-seal
```

2. Create the contract file:

```bash
clarinet contract new merit-seal
```

3. Replace the contents of `contracts/merit-seal.clar` with the MeritSeal contract source code.

4. Verify the contract compiles:

```bash
clarinet check
```

### Running Tests

Write your tests in the `tests/` directory. Run them with:

```bash
clarinet test
```

### Interactive Console

Launch the Clarinet console to interact with the contract locally:

```bash
clarinet console
```

Example session:

```clarity
;; Create an award with a threshold of 3 ratifications
(contract-call? .merit-seal create-award "Excellence in Engineering" "Awarded for outstanding technical contributions" u3)
;; => (ok u1)

;; Nominate a peer (as deployer)
(contract-call? .merit-seal nominate u1 'ST1J4G6RR643BCG8G8SR6M2D9Z9KXT2NJDRK3FBTK)
;; => (ok u1)

;; Switch sender and ratify
::set_tx_sender ST1J4G6RR643BCG8G8SR6M2D9Z9KXT2NJDRK3FBTK
;; Note: the nominee cannot ratify their own nomination

;; Switch to a different peer to ratify
::set_tx_sender ST2CY5V39NHDPWSXMW9QDT3HC3GD6Q6XX4CFRK9AG
(contract-call? .merit-seal ratify u1)
;; => (ok u1)

;; Check nomination status
(contract-call? .merit-seal get-nomination u1)
```

## Deployment

### Testnet Deployment

1. Configure your deployment plan in `settings/Devnet.toml` or generate a testnet deployment:

```bash
clarinet deployments generate --testnet
```

2. Review and edit `deployments/default.testnet-plan.yaml` to confirm the contract name and sender address.

3. Apply the deployment:

```bash
clarinet deployments apply --testnet
```

### Mainnet Deployment

1. Generate a mainnet deployment plan:

```bash
clarinet deployments generate --mainnet
```

2. Review `deployments/default.mainnet-plan.yaml` carefully. Confirm the contract name, sender wallet, and fee settings.

3. Apply the deployment:

```bash
clarinet deployments apply --mainnet
```

Mainnet deployments require a funded STX wallet to cover transaction fees. Ensure your deployer address has sufficient STX before applying.

### Post-Deployment Verification

After deployment, verify the contract is live:

```bash
stx call_read_only_contract_func <deployer-address> merit-seal get-total-awards --testnet
```

## Usage Flow

1. **Create an award** -- Any user calls `create-award` with a name, description, and ratification threshold.
2. **Nominate a peer** -- A community member calls `nominate` with the award ID and the nominee's principal address. This registers the nomination and counts as the first ratification.
3. **Peers ratify** -- Other community members call `ratify` with the nomination ID to endorse it.
4. **Automatic sealing** -- When the ratification count meets the threshold, the nomination is permanently sealed on-chain.
5. **Query records** -- Use the read-only functions to look up awards, nominations, seal counts, and ratification status.

## License

This project is provided as-is. See the repository for license details.