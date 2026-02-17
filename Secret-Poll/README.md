# Commitment Schemes Voting Smart Contract

A Clarity smart contract implementing a commit-reveal voting scheme on the Stacks blockchain. This design ensures vote privacy during the commitment phase and prevents vote manipulation by cryptographically binding voters to their choices before results are visible.

---

## Overview

The contract enables the creation of time-bounded polls where voters first commit a hash of their vote and a secret, then later reveal the actual vote and secret. Votes are only counted during the reveal phase, ensuring no voter can be influenced by the ongoing tally.

---

## How It Works

The commit-reveal scheme operates in three sequential phases:

**Commit Phase** — Voters submit a SHA-256 hash of their vote concatenated with a 32-byte secret. The actual vote remains hidden on-chain.

**Reveal Phase** — Voters submit their original vote and secret in plaintext. The contract recomputes the hash and verifies it matches the committed value before counting the vote.

**Finalization** — Once the reveal window closes, the poll creator can finalize the poll, locking the results permanently.

---

## Contract Architecture

### Data Maps

| Map | Key | Value |
|---|---|---|
| `polls` | `poll-id (uint)` | Poll metadata including vote counts, phase block heights, and active status |
| `commitments` | `{poll-id, voter}` | Commitment hash, block height committed, and reveal status |
| `revealed-votes` | `{poll-id, voter}` | Plaintext vote, secret, and block height revealed |
| `voter-participation` | `{poll-id, voter}` | Boolean tracking whether a voter has participated |

### Data Variables

| Variable | Type | Description |
|---|---|---|
| `poll-nonce` | `uint` | Auto-incrementing ID assigned to each new poll |

---

## Public Functions

### `create-poll`

Creates a new poll with a defined commit window and reveal window.

```clarity
(create-poll
  (title (string-ascii 256))
  (description (string-utf8 1024))
  (commit-duration uint)
  (reveal-duration uint)
)
```

- `title` — Non-empty string up to 256 ASCII characters.
- `description` — Non-empty string up to 1024 UTF-8 characters.
- `commit-duration` — Number of blocks the commit phase lasts.
- `reveal-duration` — Number of blocks the reveal phase lasts after the commit phase ends.

Returns the newly created `poll-id`.

---

### `commit-vote`

Submits a hashed commitment during the commit phase.

```clarity
(commit-vote (poll-id uint) (commitment-hash (buff 32)))
```

- `commitment-hash` — A 32-byte SHA-256 hash of `(vote-byte || secret)`.
- Each voter may only commit once per poll.

To construct the commitment hash off-chain:

```
commitment = sha256(vote_byte || secret_32_bytes)
```

Where `vote_byte` is `0x01` for YES and `0x00` for NO.

---

### `reveal-vote`

Reveals a previously committed vote during the reveal phase.

```clarity
(reveal-vote (poll-id uint) (vote bool) (secret (buff 32)))
```

- `vote` — The actual vote: `true` for YES, `false` for NO.
- `secret` — The exact 32-byte secret used when generating the commitment hash.
- The contract recomputes the hash and rejects any mismatch.

---

### `finalize-poll`

Permanently closes a poll after the reveal phase ends. Only callable by the poll creator.

```clarity
(finalize-poll (poll-id uint))
```

---

### `cancel-poll`

Cancels an active poll at any point before finalization. Only callable by the poll creator.

```clarity
(cancel-poll (poll-id uint))
```

---

## Read-Only Functions

| Function | Description |
|---|---|
| `get-poll` | Returns full poll metadata for a given poll ID |
| `get-commitment` | Returns the commitment record for a specific voter and poll |
| `get-revealed-vote` | Returns the revealed vote data for a specific voter and poll |
| `has-voted` | Returns whether a principal has participated in a poll |
| `get-poll-results` | Returns yes/no vote counts and finalization status |
| `is-commit-phase` | Returns true if the poll is currently in the commit phase |
| `is-reveal-phase` | Returns true if the poll is currently in the reveal phase |
| `is-poll-ended` | Returns true if the reveal phase has passed |
| `get-current-nonce` | Returns the current poll nonce (next poll ID) |
| `verify-commitment` | Utility to verify a vote and secret match a given commitment hash |

---

## Error Codes

| Constant | Code | Description |
|---|---|---|
| `ERR-NOT-AUTHORIZED` | `u100` | Caller is not permitted to perform the action |
| `ERR-POLL-NOT-FOUND` | `u101` | No poll exists with the given ID |
| `ERR-POLL-ALREADY-EXISTS` | `u102` | Poll creation conflict |
| `ERR-INVALID-PHASE` | `u103` | Action attempted in the wrong phase |
| `ERR-ALREADY-COMMITTED` | `u104` | Voter has already submitted a commitment |
| `ERR-NO-COMMITMENT-FOUND` | `u105` | No commitment exists for the voter |
| `ERR-INVALID-REVEAL` | `u106` | Revealed vote and secret do not match the commitment |
| `ERR-ALREADY-REVEALED` | `u107` | Vote has already been revealed |
| `ERR-POLL-ENDED` | `u108` | Poll is no longer active |
| `ERR-INVALID-TIMEFRAME` | `u109` | Commit or reveal duration is zero |
| `ERR-POLL-NOT-ENDED` | `u110` | Finalization attempted before the reveal phase ends |
| `ERR-INVALID-TITLE` | `u111` | Title is empty or exceeds the character limit |
| `ERR-INVALID-DESCRIPTION` | `u112` | Description is empty or exceeds the character limit |
| `ERR-INVALID-COMMITMENT` | `u113` | Commitment hash is not exactly 32 bytes |
| `ERR-INVALID-SECRET` | `u114` | Secret is not exactly 32 bytes |

---