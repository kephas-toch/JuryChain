# JuryChain

Jury assembly infrastructure with verdict recording and immutable legal proceeding documentation primitives, built on the Stacks blockchain using Clarity smart contracts.

JuryChain provides a decentralized, tamper-proof system for managing the full lifecycle of a jury trial: from juror registration and panel assembly through deliberation, voting, and final verdict recording. All verdicts and legal proceeding documents are stored immutably on-chain, creating a permanent and auditable court record.

---

## Table of Contents

- [Features](#features)
- [Technical Specifications](#technical-specifications)
- [Installation](#installation)
- [Usage Examples](#usage-examples)
- [Contract Functions](#contract-functions)
  - [Juror Management](#juror-management-functions)
  - [Case Management](#case-management-functions)
  - [Jury Voting](#jury-voting-functions)
  - [Verdict Recording](#verdict-recording-functions)
  - [Proceeding Documentation](#proceeding-documentation-functions)
  - [Read-Only Functions](#read-only-functions)
- [Case Lifecycle](#case-lifecycle)
- [Error Codes](#error-codes)
- [Deployment Guide](#deployment-guide)
- [Security Notes](#security-notes)

---

## Features

- **Juror Registry**: Any principal can self-register as a juror. The contract owner can deactivate or reactivate juror status to control eligibility.
- **Structured Case Creation**: The contract owner creates cases with full party information (plaintiff, defendant, judge) and a description, producing a unique case ID.
- **Role-Based Access Control**: Three distinct roles govern each case: contract owner (admin), judge, and juror. Each function enforces strict caller checks.
- **Jury Panel Assembly**: Judges add active, registered jurors to a panel one at a time, respecting a minimum of 6 and a maximum of 12 jurors per case.
- **Status-Gated Lifecycle**: Cases progress through five sequential statuses (Open, Jury Selected, Deliberating, Verdict Rendered, Closed). Functions are only callable at the correct stage, preventing out-of-order operations.
- **On-Chain Voting**: Each seated juror casts a single vote (guilty or not guilty) during the deliberation phase. Votes are recorded per panel member and cannot be recast.
- **Immutable Verdict Records**: Verdicts are written using `map-insert`, ensuring the record cannot be overwritten after initial submission. Supported verdict types are Guilty, Not Guilty, Hung Jury, and Mistrial.
- **Immutable Proceeding Documents**: Legal documents (identified by their off-chain SHA-256 hash) are submitted and stored with `map-insert`, creating a permanent on-chain index. Judges can seal proceedings to mark them as part of the official court record.
- **Full Audit Trail**: Every case update records the Stacks block height at creation and last modification, providing a verifiable timestamp for all state transitions.
- **Read-Only Query Interface**: A complete set of read-only functions allows any caller to inspect case details, juror profiles, panel membership, verdicts, and proceedings without incurring transaction fees.

---

## Technical Specifications

| Property | Value |
|---|---|
| Blockchain | Stacks |
| Smart Contract Language | Clarity 3 |
| Development Framework | Clarinet |
| Contract Name | `JuryChain` |
| Contract File | `JuryChain_contract/contracts/JuryChain.clar` |
| Clarity Epoch | Latest |
| Minimum Jurors per Panel | 6 |
| Maximum Jurors per Panel | 12 |
| Contract Version | 1.0.0 |

### Verdict Type Codes

| Code | Meaning |
|---|---|
| `u1` | Guilty |
| `u2` | Not Guilty |
| `u3` | Hung Jury |
| `u4` | Mistrial |

### Case Status Codes

| Code | Status |
|---|---|
| `u1` | Open |
| `u2` | Jury Selected |
| `u3` | Deliberating |
| `u4` | Verdict Rendered |
| `u5` | Closed |

### Data Maps

| Map | Key | Description |
|---|---|---|
| `cases` | `case-id` | Full case record including parties, judge, status, and juror count |
| `jurors` | `juror` | Juror profile with name, active status, and service history |
| `jury-panels` | `case-id + juror` | Panel membership and per-juror vote record |
| `panel-jurors` | `case-id + index` | Ordered index of jurors for panel enumeration |
| `verdicts` | `case-id` | Immutable verdict record (written once via `map-insert`) |
| `proceedings` | `proceeding-id` | Immutable proceeding document record (written once via `map-insert`) |
| `case-proceedings-count` | `case-id` | Running count of documents filed per case |
| `juror-current-case` | `juror` | Active case assignment for a juror |

---

## Installation

### Prerequisites

- [Node.js](https://nodejs.org/) v18 or later
- [Clarinet](https://github.com/hirosystems/clarinet) v2 or later

Install Clarinet via Homebrew (macOS/Linux):

```bash
brew install clarinet
```

Or download a binary release from the [Clarinet GitHub releases page](https://github.com/hirosystems/clarinet/releases).

### Clone the Repository

```bash
git clone <repository-url>
cd JuryChain
```

### Install JavaScript Dependencies

```bash
cd JuryChain_contract
npm install
```

### Verify the Setup

```bash
clarinet check
```

A successful check confirms that the contract compiles without errors. To launch an interactive REPL with the contract pre-loaded:

```bash
clarinet console
```

---

## Usage Examples

The examples below use the Clarinet console. Replace principal addresses with actual Stacks addresses when deploying to Testnet or Mainnet.

### 1. Register a Juror

Any principal registers themselves as an available juror:

```clarity
(contract-call? .JuryChain register-juror "Jane Smith")
```

### 2. Create a Case (Admin Only)

The contract owner opens a new case and assigns a judge:

```clarity
(contract-call? .JuryChain create-case
  "State v. Example"
  "Criminal case regarding alleged contract fraud."
  'ST1SJ3DTE5DN7X54YDH5D64R3BCB6A2AG2ZQ8YPD5   ;; plaintiff
  'ST2CY5V39NHDPWSXMW9QDT3HC3GD6Q6XX4CFRK9AG   ;; defendant
  'ST2JHG361ZXG51QTKY2NQCVBPPRRE2KZB1HR05NNC   ;; judge
)
;; Returns (ok u1) — the new case ID
```

### 3. Add Jurors to the Panel (Judge Only)

The assigned judge adds registered, active jurors one at a time:

```clarity
(contract-call? .JuryChain add-juror-to-panel u1 'ST2NEB84ASENDXKYGJPQW86YXQCEFEX2ZQPG87ND)
(contract-call? .JuryChain add-juror-to-panel u1 'ST2REHHS5J3CERCRBEPMGH7921Q6PYKAADT7JP2VB)
;; ... repeat until at least 6 jurors are added
```

### 4. Seat the Jury (Judge Only)

Once at least 6 jurors are on the panel, the judge officially seats the jury:

```clarity
(contract-call? .JuryChain seat-jury u1)
```

### 5. Begin Deliberation (Judge Only)

```clarity
(contract-call? .JuryChain begin-deliberation u1)
```

### 6. Submit a Legal Document

The judge, plaintiff, or defendant anchors a document hash on-chain:

```clarity
(contract-call? .JuryChain submit-proceeding
  u1
  "evidence"
  "Exhibit A - Financial Records"
  0x9f86d081884c7d659a2feaa0c55ad015a3bf4f1b2b0b822cd15d6c15b0f00a08
)
;; Returns (ok u1) — the new proceeding ID
```

### 7. Cast a Vote (Juror Only)

Each juror on the panel casts exactly one vote during deliberation:

```clarity
;; Vote guilty (u1) or not-guilty (u2)
(contract-call? .JuryChain cast-vote u1 u1)
```

### 8. Record the Verdict (Judge Only)

The judge records the final verdict, which is permanently stored on-chain:

```clarity
(contract-call? .JuryChain record-verdict
  u1        ;; case-id
  u1        ;; verdict: guilty
  u8        ;; guilty-votes
  u4        ;; not-guilty-votes
  "Unanimous on primary count; hung on lesser charge."
)
```

### 9. Seal a Proceeding (Judge Only)

```clarity
(contract-call? .JuryChain seal-proceeding u1)
```

### 10. Close the Case (Judge Only)

```clarity
(contract-call? .JuryChain close-case u1)
```

### Reading State

```clarity
;; Retrieve full case details
(contract-call? .JuryChain get-case u1)

;; Check if a verdict exists
(contract-call? .JuryChain has-verdict u1)

;; Get the immutable verdict record
(contract-call? .JuryChain get-verdict u1)

;; Check panel membership
(contract-call? .JuryChain is-on-panel u1 'ST2NEB84ASENDXKYGJPQW86YXQCEFEX2ZQPG87ND)

;; Get total cases created
(contract-call? .JuryChain get-case-count)
```

---

## Contract Functions

### Juror Management Functions

#### `register-juror`

```clarity
(define-public (register-juror (name (string-ascii 100))))
```

Registers the transaction sender as an active juror. Each principal may only register once. Returns `(ok principal)` on success.

**Access**: Any principal
**Errors**: `ERR-JUROR-ALREADY-REGISTERED` if the sender is already registered

---

#### `deactivate-juror`

```clarity
(define-public (deactivate-juror (juror principal)))
```

Marks a registered juror as inactive, preventing them from being added to future panels. Has no effect on panels they are already seated on.

**Access**: Contract owner only
**Errors**: `ERR-NOT-AUTHORIZED`, `ERR-JUROR-NOT-FOUND`

---

#### `reactivate-juror`

```clarity
(define-public (reactivate-juror (juror principal)))
```

Restores an inactive juror to active status, making them eligible for panel assignment again.

**Access**: Contract owner only
**Errors**: `ERR-NOT-AUTHORIZED`, `ERR-JUROR-NOT-FOUND`

---

### Case Management Functions

#### `create-case`

```clarity
(define-public (create-case
  (title       (string-ascii 100))
  (description (string-ascii 500))
  (plaintiff   principal)
  (defendant   principal)
  (judge       principal)
))
```

Creates a new legal case in `STATUS-OPEN` and initializes its proceedings counter. Returns `(ok uint)` where the `uint` is the new case ID.

**Access**: Contract owner only
**Errors**: `ERR-NOT-AUTHORIZED`

---

#### `add-juror-to-panel`

```clarity
(define-public (add-juror-to-panel (case-id uint) (juror principal)))
```

Adds an active, registered juror to a case panel. Records the juror at the next available index. Also sets the juror's current case assignment. The case must be in `STATUS-OPEN` and the panel must have fewer than 12 members.

**Access**: Assigned judge for the case
**Errors**: `ERR-NOT-AUTHORIZED`, `ERR-CASE-NOT-FOUND`, `ERR-JUROR-NOT-FOUND`, `ERR-INVALID-STATUS`, `ERR-JUROR-NOT-ACTIVE`, `ERR-JUROR-ALREADY-ON-PANEL`, `ERR-PANEL-FULL`

---

#### `seat-jury`

```clarity
(define-public (seat-jury (case-id uint)))
```

Advances the case from `STATUS-OPEN` to `STATUS-JURY-SELECTED`. Requires that at least 6 jurors have been added to the panel.

**Access**: Assigned judge for the case
**Errors**: `ERR-NOT-AUTHORIZED`, `ERR-CASE-NOT-FOUND`, `ERR-INVALID-STATUS`, `ERR-INSUFFICIENT-JURY`

---

#### `begin-deliberation`

```clarity
(define-public (begin-deliberation (case-id uint)))
```

Advances the case from `STATUS-JURY-SELECTED` to `STATUS-DELIBERATING`, opening the voting window for all seated jurors.

**Access**: Assigned judge for the case
**Errors**: `ERR-NOT-AUTHORIZED`, `ERR-CASE-NOT-FOUND`, `ERR-INVALID-STATUS`

---

#### `close-case`

```clarity
(define-public (close-case (case-id uint)))
```

Advances the case from `STATUS-VERDICT-RENDERED` to `STATUS-CLOSED`. After closing, no new proceedings may be submitted.

**Access**: Assigned judge for the case
**Errors**: `ERR-NOT-AUTHORIZED`, `ERR-CASE-NOT-FOUND`, `ERR-INVALID-STATUS`

---

### Jury Voting Functions

#### `cast-vote`

```clarity
(define-public (cast-vote (case-id uint) (vote uint)))
```

Records the calling juror's vote for a case in `STATUS-DELIBERATING`. Valid vote values are `u1` (guilty) or `u2` (not guilty). Each juror may vote exactly once.

**Access**: Jurors who are members of the case panel
**Errors**: `ERR-CASE-NOT-FOUND`, `ERR-JUROR-NOT-ON-PANEL`, `ERR-INVALID-STATUS`, `ERR-ALREADY-VOTED`

---

### Verdict Recording Functions

#### `record-verdict`

```clarity
(define-public (record-verdict
  (case-id          uint)
  (verdict          uint)
  (guilty-votes     uint)
  (not-guilty-votes uint)
  (notes            (string-ascii 500))
))
```

Records the final verdict for a case in `STATUS-DELIBERATING`. The verdict is stored using `map-insert`, making it permanently immutable — any future call for the same case will fail. Advances the case to `STATUS-VERDICT-RENDERED`.

Valid verdict codes:

| Value | Meaning |
|---|---|
| `u1` | Guilty |
| `u2` | Not Guilty |
| `u3` | Hung Jury |
| `u4` | Mistrial |

**Access**: Assigned judge for the case
**Errors**: `ERR-NOT-AUTHORIZED`, `ERR-CASE-NOT-FOUND`, `ERR-INVALID-STATUS`, `ERR-VERDICT-ALREADY-RECORDED`

---

### Proceeding Documentation Functions

#### `submit-proceeding`

```clarity
(define-public (submit-proceeding
  (case-id         uint)
  (proceeding-type (string-ascii 50))
  (title           (string-ascii 100))
  (document-hash   (buff 32))
))
```

Submits an off-chain legal document to the on-chain record by storing its 32-byte hash. The document record is written with `map-insert` and cannot be modified after submission. The case must not be closed. Returns `(ok uint)` where the `uint` is the new proceeding ID.

The `document-hash` should be the SHA-256 hash of the source document, enabling off-chain verification against the on-chain anchor.

**Access**: Judge, plaintiff, defendant, or contract owner
**Errors**: `ERR-NOT-AUTHORIZED`, `ERR-CASE-NOT-FOUND`, `ERR-CASE-CLOSED`

---

#### `seal-proceeding`

```clarity
(define-public (seal-proceeding (proceeding-id uint)))
```

Sets the `is-sealed` flag on a proceeding to `true`, marking it as part of the official, judge-verified court record.

**Access**: Assigned judge for the case the proceeding belongs to
**Errors**: `ERR-NOT-AUTHORIZED`, `ERR-PROCEEDING-NOT-FOUND`, `ERR-CASE-NOT-FOUND`

---

### Read-Only Functions

All read-only functions are free to call and return an `optional` result (`(some ...)` or `none`).

| Function | Parameters | Returns |
|---|---|---|
| `get-case` | `case-id uint` | Case record or `none` |
| `get-juror` | `juror principal` | Juror profile or `none` |
| `get-panel-member` | `case-id uint, juror principal` | Panel entry with vote status or `none` |
| `get-panel-juror-at-index` | `case-id uint, index uint` | Principal at panel index or `none` |
| `get-verdict` | `case-id uint` | Immutable verdict record or `none` |
| `has-verdict` | `case-id uint` | `bool` — `true` if a verdict exists |
| `get-proceeding` | `proceeding-id uint` | Proceeding document record or `none` |
| `get-case-proceedings-count` | `case-id uint` | Count of documents filed or `none` |
| `is-on-panel` | `case-id uint, juror principal` | `bool` — `true` if juror is on the panel |
| `get-juror-current-case` | `juror principal` | Current case assignment or `none` |
| `get-case-count` | — | `uint` — total cases ever created |
| `get-proceeding-count` | — | `uint` — total proceedings ever submitted |
| `get-contract-owner` | — | `principal` — contract deployer address |

---

## Case Lifecycle

Cases move through statuses in strict forward-only order. Each transition is gated by the appropriate role check and status assertion.

```
  [Contract Owner]            [Judge]                    [Jurors]
       |                         |                           |
  create-case              add-juror-to-panel           cast-vote
       |                         |                           |
       v                         v                           v
  STATUS-OPEN  ----seat-jury----> STATUS-JURY-SELECTED
                                         |
                              begin-deliberation
                                         |
                                         v
                               STATUS-DELIBERATING <--- cast-vote (jurors)
                                         |
                               record-verdict (judge)
                                         |
                                         v
                             STATUS-VERDICT-RENDERED
                                         |
                                  close-case (judge)
                                         |
                                         v
                                  STATUS-CLOSED
```

Proceeding documents may be submitted at any status except `STATUS-CLOSED`. Sealing may occur at any point while the case is active.

---

## Error Codes

| Constant | Code | Trigger Condition |
|---|---|---|
| `ERR-NOT-AUTHORIZED` | `u100` | Caller does not have the required role |
| `ERR-CASE-NOT-FOUND` | `u101` | No case exists for the given `case-id` |
| `ERR-JUROR-NOT-FOUND` | `u104` | No juror registered at the given principal |
| `ERR-JUROR-ALREADY-REGISTERED` | `u105` | Caller is already a registered juror |
| `ERR-JUROR-NOT-ACTIVE` | `u106` | Juror has been deactivated |
| `ERR-JUROR-ALREADY-ON-PANEL` | `u107` | Juror is already a member of this panel |
| `ERR-JUROR-NOT-ON-PANEL` | `u108` | Caller is not a member of this case panel |
| `ERR-PANEL-FULL` | `u109` | Panel has reached the maximum of 12 jurors |
| `ERR-VERDICT-ALREADY-RECORDED` | `u110` | A verdict has already been recorded for this case |
| `ERR-INSUFFICIENT-JURY` | `u111` | Fewer than 6 jurors on the panel |
| `ERR-ALREADY-VOTED` | `u112` | Juror has already cast a vote for this case |
| `ERR-PROCEEDING-NOT-FOUND` | `u113` | No proceeding exists for the given `proceeding-id` |
| `ERR-INVALID-STATUS` | `u114` | Case is not in the required status for this operation |
| `ERR-CASE-CLOSED` | `u115` | Operation not permitted on a closed case |

---

## Deployment Guide

### Local Development (Devnet)

1. Start a local Clarinet devnet:

   ```bash
   cd JuryChain_contract
   clarinet integrate
   ```

   This launches a local Bitcoin node, Stacks node, and Stacks API instance using Docker. The deployer account and wallet accounts are pre-funded as defined in `settings/Devnet.toml`.

2. The contract is deployed automatically by Clarinet using the configuration in `Clarinet.toml`.

3. Interact via the Clarinet console or through the Stacks API at `http://localhost:3999`.

### Testnet Deployment

1. Obtain Testnet STX from the [Stacks Testnet Faucet](https://explorer.hiro.so/sandbox/faucet?chain=testnet).

2. Deploy using the Clarinet CLI with your deployer wallet:

   ```bash
   clarinet deployments apply --testnet --manifest-path JuryChain_contract/Clarinet.toml
   ```

3. Confirm the deployment by searching for your deployer address on the [Stacks Testnet Explorer](https://explorer.hiro.so/?chain=testnet).

### Mainnet Deployment

1. Ensure your deployer wallet holds sufficient STX to cover deployment fees.

2. Generate a deployment plan:

   ```bash
   clarinet deployments generate --mainnet
   ```

3. Review the generated plan carefully, then apply:

   ```bash
   clarinet deployments apply --mainnet
   ```

4. Record the deployed contract address. The `CONTRACT-OWNER` constant is bound at deployment time to `tx-sender`, so the deploying principal becomes the permanent contract administrator.

### Running Tests

```bash
cd JuryChain_contract
npm test
```

Tests use the Clarinet JS SDK via Vitest and run against a simulated network (`simnet`).

---

## Security Notes

**Immutable Records via `map-insert`**
Both verdicts and proceeding documents use `map-insert` rather than `map-set`. Clarity's `map-insert` is a no-op if a key already exists and returns `false`, which the contract asserts against. This design guarantees that once a verdict or proceeding is written, it can never be overwritten, altered, or deleted by any party, including the contract owner.

**Contract Owner Is Set at Deploy Time**
The `CONTRACT-OWNER` constant is assigned the value of `tx-sender` at the time of deployment and cannot be changed afterward. The deploying principal retains administrative privileges (creating cases, managing jurors) permanently. Use a secure, dedicated deployment address.

**Judge Authority Is Per-Case**
The judge principal is set when a case is created and cannot be changed. All judge-restricted operations (`add-juror-to-panel`, `seat-jury`, `begin-deliberation`, `record-verdict`, `close-case`, `seal-proceeding`) verify that `tx-sender` matches the judge field of the specific case. There is no global judge role.

**No Vote Anonymity On-Chain**
Juror votes are stored in the `jury-panels` map, which is publicly readable on the Stacks blockchain. While votes are only castable during the `STATUS-DELIBERATING` phase and are one-time-only, the mapping of juror principal to vote value is not private. Applications requiring ballot secrecy should implement a commit-reveal scheme or zero-knowledge proof layer on top of this contract.

**Status Transitions Are One-Way**
The contract enforces a strict forward-only lifecycle. There is no mechanism to reopen a closed case, undo a verdict, or move a case back to a previous status. Ensure deliberation is complete before calling `record-verdict`.

**Off-Chain Document Integrity**
The `submit-proceeding` function stores a 32-byte hash of the source document, not the document itself. The integrity guarantee relies on the submitter providing the correct hash. Verifiers must independently hash the off-chain document and compare it against the on-chain record. It is strongly recommended to use SHA-256 as the hashing algorithm for all submitted document hashes.

**Input Length Limits**
Clarity enforces the string length constraints declared in the contract. Callers must ensure:
- Case title: 100 ASCII characters maximum
- Case description: 500 ASCII characters maximum
- Verdict notes: 500 ASCII characters maximum
- Juror name: 100 ASCII characters maximum
- Proceeding title: 100 ASCII characters maximum
- Proceeding type: 50 ASCII characters maximum

**No Token or Value Transfer**
JuryChain does not handle STX or SIP-010 tokens. All operations are state-transition calls with no value at risk from reentrancy or economic attacks. Standard Stacks transaction fees apply to all public function calls.
