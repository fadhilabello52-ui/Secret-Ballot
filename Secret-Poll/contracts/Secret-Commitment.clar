;; Commitment Schemes for Voting Smart Contract

;; Constants
(define-constant CONTRACT-OWNER tx-sender)
(define-constant ERR-NOT-AUTHORIZED (err u100))
(define-constant ERR-POLL-NOT-FOUND (err u101))
(define-constant ERR-POLL-ALREADY-EXISTS (err u102))
(define-constant ERR-INVALID-PHASE (err u103))
(define-constant ERR-ALREADY-COMMITTED (err u104))
(define-constant ERR-NO-COMMITMENT-FOUND (err u105))
(define-constant ERR-INVALID-REVEAL (err u106))
(define-constant ERR-ALREADY-REVEALED (err u107))
(define-constant ERR-POLL-ENDED (err u108))
(define-constant ERR-INVALID-TIMEFRAME (err u109))
(define-constant ERR-POLL-NOT-ENDED (err u110))
(define-constant ERR-INVALID-TITLE (err u111))
(define-constant ERR-INVALID-DESCRIPTION (err u112))
(define-constant ERR-INVALID-COMMITMENT (err u113))
(define-constant ERR-INVALID-SECRET (err u114))

;; Data Variables
(define-data-var poll-nonce uint u0)

;; Data Maps
(define-map polls
    uint
    {
        creator: principal,
        title: (string-ascii 256),
        description: (string-utf8 1024),
        commit-end-block: uint,
        reveal-end-block: uint,
        yes-votes: uint,
        no-votes: uint,
        total-voters: uint,
        is-active: bool
    }
)

(define-map commitments
    {poll-id: uint, voter: principal}
    {
        commitment-hash: (buff 32),
        committed-at: uint,
        revealed: bool
    }
)

(define-map revealed-votes
    {poll-id: uint, voter: principal}
    {
        vote: bool,
        secret: (buff 32),
        revealed-at: uint
    }
)

(define-map voter-participation
    {poll-id: uint, voter: principal}
    bool
)

;; Read-Only Functions
(define-read-only (get-poll (poll-id uint))
    (ok (unwrap! (map-get? polls poll-id) ERR-POLL-NOT-FOUND))
)

(define-read-only (get-commitment (poll-id uint) (voter principal))
    (ok (unwrap! (map-get? commitments {poll-id: poll-id, voter: voter}) ERR-NO-COMMITMENT-FOUND))
)

(define-read-only (get-revealed-vote (poll-id uint) (voter principal))
    (ok (unwrap! (map-get? revealed-votes {poll-id: poll-id, voter: voter}) ERR-NO-COMMITMENT-FOUND))
)

(define-read-only (has-voted (poll-id uint) (voter principal))
    (ok (default-to false (map-get? voter-participation {poll-id: poll-id, voter: voter})))
)

(define-read-only (get-poll-results (poll-id uint))
    (let (
        (poll (unwrap! (map-get? polls poll-id) ERR-POLL-NOT-FOUND))
    )
    (ok {
        yes-votes: (get yes-votes poll),
        no-votes: (get no-votes poll),
        total-voters: (get total-voters poll),
        is-finalized: (>= stacks-block-height (get reveal-end-block poll))
    }))
)

(define-read-only (is-commit-phase (poll-id uint))
    (let (
        (poll (unwrap! (map-get? polls poll-id) ERR-POLL-NOT-FOUND))
    )
    (ok (and
        (< stacks-block-height (get commit-end-block poll))
        (get is-active poll)
    )))
)

(define-read-only (is-reveal-phase (poll-id uint))
    (let (
        (poll (unwrap! (map-get? polls poll-id) ERR-POLL-NOT-FOUND))
    )
    (ok (and
        (>= stacks-block-height (get commit-end-block poll))
        (< stacks-block-height (get reveal-end-block poll))
        (get is-active poll)
    )))
)

(define-read-only (is-poll-ended (poll-id uint))
    (let (
        (poll (unwrap! (map-get? polls poll-id) ERR-POLL-NOT-FOUND))
    )
    (ok (>= stacks-block-height (get reveal-end-block poll))))
)

(define-read-only (get-current-nonce)
    (ok (var-get poll-nonce))
)

(define-read-only (verify-commitment (vote bool) (secret (buff 32)) (commitment (buff 32)))
    (let (
        (vote-buffer (if vote 0x01 0x00))
        (combined (concat vote-buffer secret))
        (computed-hash (sha256 combined))
    )
    (ok (is-eq computed-hash commitment)))
)

;; Public Functions
(define-public (create-poll
    (title (string-ascii 256))
    (description (string-utf8 1024))
    (commit-duration uint)
    (reveal-duration uint)
)
    (let (
        (poll-id (var-get poll-nonce))
        (commit-end (+ stacks-block-height commit-duration))
        (reveal-end (+ commit-end reveal-duration))
        (title-len (len title))
        (desc-len (len description))
    )
    ;; Validate durations
    (asserts! (> commit-duration u0) ERR-INVALID-TIMEFRAME)
    (asserts! (> reveal-duration u0) ERR-INVALID-TIMEFRAME)

    ;; Validate title: must be non-empty and within max length
    (asserts! (and (> title-len u0) (<= title-len u256)) ERR-INVALID-TITLE)

    ;; Validate description: must be non-empty and within max length
    (asserts! (and (> desc-len u0) (<= desc-len u1024)) ERR-INVALID-DESCRIPTION)

    (map-set polls poll-id {
        creator: tx-sender,
        title: title,
        description: description,
        commit-end-block: commit-end,
        reveal-end-block: reveal-end,
        yes-votes: u0,
        no-votes: u0,
        total-voters: u0,
        is-active: true
    })

    (var-set poll-nonce (+ poll-id u1))
    (ok poll-id))
)

(define-public (commit-vote (poll-id uint) (commitment-hash (buff 32)))
    (let (
        (poll (unwrap! (map-get? polls poll-id) ERR-POLL-NOT-FOUND))
        (existing-commitment (map-get? commitments {poll-id: poll-id, voter: tx-sender}))
    )
    (asserts! (get is-active poll) ERR-POLL-ENDED)
    (asserts! (< stacks-block-height (get commit-end-block poll)) ERR-INVALID-PHASE)
    (asserts! (is-none existing-commitment) ERR-ALREADY-COMMITTED)

    ;; Validate commitment-hash: must be exactly 32 bytes
    (asserts! (is-eq (len commitment-hash) u32) ERR-INVALID-COMMITMENT)

    (map-set commitments {poll-id: poll-id, voter: tx-sender} {
        commitment-hash: commitment-hash,
        committed-at: stacks-block-height,
        revealed: false
    })

    (map-set voter-participation {poll-id: poll-id, voter: tx-sender} true)
    (ok true))
)

(define-public (reveal-vote (poll-id uint) (vote bool) (secret (buff 32)))
    (let (
        (poll (unwrap! (map-get? polls poll-id) ERR-POLL-NOT-FOUND))
        (commitment-data (unwrap! (map-get? commitments {poll-id: poll-id, voter: tx-sender}) ERR-NO-COMMITMENT-FOUND))
        (vote-buffer (if vote 0x01 0x00))
        (combined (concat vote-buffer secret))
        (computed-hash (sha256 combined))
    )
    (asserts! (get is-active poll) ERR-POLL-ENDED)
    (asserts! (>= stacks-block-height (get commit-end-block poll)) ERR-INVALID-PHASE)
    (asserts! (< stacks-block-height (get reveal-end-block poll)) ERR-INVALID-PHASE)
    (asserts! (not (get revealed commitment-data)) ERR-ALREADY-REVEALED)
    (asserts! (is-eq computed-hash (get commitment-hash commitment-data)) ERR-INVALID-REVEAL)

    ;; Validate secret: must be exactly 32 bytes before storing
    (asserts! (is-eq (len secret) u32) ERR-INVALID-SECRET)

    (map-set commitments {poll-id: poll-id, voter: tx-sender}
        (merge commitment-data {revealed: true}))

    (map-set revealed-votes {poll-id: poll-id, voter: tx-sender} {
        vote: vote,
        secret: secret,
        revealed-at: stacks-block-height
    })

    (map-set polls poll-id
        (merge poll {
            yes-votes: (if vote (+ (get yes-votes poll) u1) (get yes-votes poll)),
            no-votes: (if vote (get no-votes poll) (+ (get no-votes poll) u1)),
            total-voters: (+ (get total-voters poll) u1)
        }))
    (ok true))
)

(define-public (finalize-poll (poll-id uint))
    (let (
        (poll (unwrap! (map-get? polls poll-id) ERR-POLL-NOT-FOUND))
    )
    (asserts! (is-eq tx-sender (get creator poll)) ERR-NOT-AUTHORIZED)
    (asserts! (>= stacks-block-height (get reveal-end-block poll)) ERR-POLL-NOT-ENDED)
    (asserts! (get is-active poll) ERR-POLL-ENDED)

    (map-set polls poll-id (merge poll {is-active: false}))
    (ok true))
)

(define-public (cancel-poll (poll-id uint))
    (let (
        (poll (unwrap! (map-get? polls poll-id) ERR-POLL-NOT-FOUND))
    )
    (asserts! (is-eq tx-sender (get creator poll)) ERR-NOT-AUTHORIZED)
    (asserts! (get is-active poll) ERR-POLL-ENDED)

    (map-set polls poll-id (merge poll {is-active: false}))
    (ok true))
)