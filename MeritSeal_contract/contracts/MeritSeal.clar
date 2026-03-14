;; title: MeritSeal
;; version: 1.0.0
;; summary: A merit-based acknowledgment system for peer-ratified excellence awards
;; description: MeritSeal allows organizations to create awards, nominate recipients,
;;   and have peers ratify those nominations through on-chain voting. Once a
;;   configurable ratification threshold is met, the award is sealed on-chain
;;   as a permanent record of excellence.

;; ---------------------------------------------------------------
;; Constants
;; ---------------------------------------------------------------

;; Contract deployer is the admin
(define-constant CONTRACT_OWNER tx-sender)

;; Error codes
(define-constant ERR_UNAUTHORIZED (err u100))
(define-constant ERR_ALREADY_EXISTS (err u101))
(define-constant ERR_NOT_FOUND (err u102))
(define-constant ERR_ALREADY_RATIFIED (err u103))
(define-constant ERR_ALREADY_SEALED (err u104))
(define-constant ERR_SELF_NOMINATE (err u105))
(define-constant ERR_SELF_RATIFY (err u106))
(define-constant ERR_INVALID_THRESHOLD (err u107))
(define-constant ERR_NOMINATION_NOT_ACTIVE (err u108))

;; Nomination status values
(define-constant STATUS_ACTIVE u1)
(define-constant STATUS_SEALED u2)
(define-constant STATUS_REVOKED u3)

;; ---------------------------------------------------------------
;; Data Variables
;; ---------------------------------------------------------------

;; Auto-incrementing ID counters
(define-data-var next-award-id uint u1)
(define-data-var next-nomination-id uint u1)

;; Default number of ratifications needed to seal a nomination
(define-data-var default-threshold uint u3)

;; ---------------------------------------------------------------
;; Data Maps
;; ---------------------------------------------------------------

;; Award categories (e.g. "Excellence in Engineering", "Milestone: 1 Year")
(define-map awards
  uint
  {
    name: (string-ascii 64),
    description: (string-ascii 256),
    creator: principal,
    threshold: uint,
    created-at: uint
  }
)

;; Nominations: a specific recipient nominated for a specific award
(define-map nominations
  uint
  {
    award-id: uint,
    nominee: principal,
    nominator: principal,
    ratification-count: uint,
    status: uint,
    created-at: uint,
    sealed-at: uint
  }
)

;; Track whether a peer has already ratified a given nomination
(define-map ratifications
  { nomination-id: uint, ratifier: principal }
  bool
)

;; Track sealed awards per recipient for easy lookup
(define-map recipient-seal-count
  principal
  uint
)

;; Track total nominations per award
(define-map award-nomination-count
  uint
  uint
)

;; ---------------------------------------------------------------
;; Private Functions
;; ---------------------------------------------------------------

;; Check if caller is the contract owner
(define-private (is-contract-owner)
  (is-eq tx-sender CONTRACT_OWNER)
)

;; ---------------------------------------------------------------
;; Public Functions
;; ---------------------------------------------------------------

;; --- Admin Functions ---

;; Update the default ratification threshold (admin only)
(define-public (set-default-threshold (new-threshold uint))
  (begin
    (asserts! (is-contract-owner) ERR_UNAUTHORIZED)
    (asserts! (> new-threshold u0) ERR_INVALID_THRESHOLD)
    (var-set default-threshold new-threshold)
    (ok true)
  )
)

;; --- Award Management ---

;; Create a new award category
(define-public (create-award
    (name (string-ascii 64))
    (description (string-ascii 256))
    (threshold uint)
  )
  (let
    (
      (award-id (var-get next-award-id))
      (final-threshold (if (> threshold u0) threshold (var-get default-threshold)))
    )
    (map-set awards award-id {
      name: name,
      description: description,
      creator: tx-sender,
      threshold: final-threshold,
      created-at: stacks-block-height
    })
    (map-set award-nomination-count award-id u0)
    (var-set next-award-id (+ award-id u1))
    (ok award-id)
  )
)

;; --- Nomination Functions ---

;; Nominate a peer for an award
(define-public (nominate (award-id uint) (nominee principal))
  (let
    (
      (nomination-id (var-get next-nomination-id))
      (award (unwrap! (map-get? awards award-id) ERR_NOT_FOUND))
      (current-count (default-to u0 (map-get? award-nomination-count award-id)))
    )
    ;; Cannot nominate yourself
    (asserts! (not (is-eq tx-sender nominee)) ERR_SELF_NOMINATE)

    ;; Store the nomination
    (map-set nominations nomination-id {
      award-id: award-id,
      nominee: nominee,
      nominator: tx-sender,
      ratification-count: u0,
      status: STATUS_ACTIVE,
      created-at: stacks-block-height,
      sealed-at: u0
    })

    ;; The nominator's vote counts as the first ratification
    (map-set ratifications { nomination-id: nomination-id, ratifier: tx-sender } true)
    (map-set nominations nomination-id
      (merge
        (unwrap-panic (map-get? nominations nomination-id))
        { ratification-count: u1 }
      )
    )

    ;; Update counters
    (map-set award-nomination-count award-id (+ current-count u1))
    (var-set next-nomination-id (+ nomination-id u1))

    ;; Check if threshold is already met (threshold = 1)
    (if (<= (get threshold award) u1)
      (seal-nomination nomination-id)
      (ok nomination-id)
    )
  )
)

;; Ratify (endorse) an existing nomination
(define-public (ratify (nomination-id uint))
  (let
    (
      (nomination (unwrap! (map-get? nominations nomination-id) ERR_NOT_FOUND))
      (award (unwrap! (map-get? awards (get award-id nomination)) ERR_NOT_FOUND))
      (new-count (+ (get ratification-count nomination) u1))
    )
    ;; Must be an active nomination
    (asserts! (is-eq (get status nomination) STATUS_ACTIVE) ERR_NOMINATION_NOT_ACTIVE)
    ;; Cannot ratify your own nomination (nominee cannot self-ratify)
    (asserts! (not (is-eq tx-sender (get nominee nomination))) ERR_SELF_RATIFY)
    ;; Cannot ratify twice
    (asserts!
      (is-none (map-get? ratifications { nomination-id: nomination-id, ratifier: tx-sender }))
      ERR_ALREADY_RATIFIED
    )

    ;; Record the ratification
    (map-set ratifications { nomination-id: nomination-id, ratifier: tx-sender } true)
    (map-set nominations nomination-id
      (merge nomination { ratification-count: new-count })
    )

    ;; If threshold met, seal the nomination
    (if (>= new-count (get threshold award))
      (seal-nomination nomination-id)
      (ok nomination-id)
    )
  )
)

;; Revoke an active nomination (only the original nominator or admin can revoke)
(define-public (revoke-nomination (nomination-id uint))
  (let
    (
      (nomination (unwrap! (map-get? nominations nomination-id) ERR_NOT_FOUND))
    )
    (asserts! (is-eq (get status nomination) STATUS_ACTIVE) ERR_NOMINATION_NOT_ACTIVE)
    (asserts!
      (or (is-eq tx-sender (get nominator nomination)) (is-contract-owner))
      ERR_UNAUTHORIZED
    )
    (map-set nominations nomination-id
      (merge nomination { status: STATUS_REVOKED })
    )
    (ok true)
  )
)

;; --- Internal Sealing ---

;; Seal a nomination once threshold is reached (private)
(define-private (seal-nomination (nomination-id uint))
  (let
    (
      (nomination (unwrap-panic (map-get? nominations nomination-id)))
      (nominee (get nominee nomination))
      (current-seals (default-to u0 (map-get? recipient-seal-count nominee)))
    )
    (map-set nominations nomination-id
      (merge nomination {
        status: STATUS_SEALED,
        sealed-at: stacks-block-height
      })
    )
    (map-set recipient-seal-count nominee (+ current-seals u1))
    (ok nomination-id)
  )
)

;; ---------------------------------------------------------------
;; Read-Only Functions
;; ---------------------------------------------------------------

;; Get award details
(define-read-only (get-award (award-id uint))
  (map-get? awards award-id)
)

;; Get nomination details
(define-read-only (get-nomination (nomination-id uint))
  (map-get? nominations nomination-id)
)

;; Check if a principal has ratified a specific nomination
(define-read-only (has-ratified (nomination-id uint) (ratifier principal))
  (default-to false (map-get? ratifications { nomination-id: nomination-id, ratifier: ratifier }))
)

;; Get the number of sealed awards for a recipient
(define-read-only (get-seal-count (recipient principal))
  (default-to u0 (map-get? recipient-seal-count recipient))
)

;; Get the number of nominations for an award
(define-read-only (get-award-nomination-count (award-id uint))
  (default-to u0 (map-get? award-nomination-count award-id))
)

;; Check if a nomination has been sealed
(define-read-only (is-sealed (nomination-id uint))
  (match (map-get? nominations nomination-id)
    nomination (is-eq (get status nomination) STATUS_SEALED)
    false
  )
)

;; Get the current default threshold
(define-read-only (get-default-threshold)
  (var-get default-threshold)
)

;; Get the total number of awards created
(define-read-only (get-total-awards)
  (- (var-get next-award-id) u1)
)

;; Get the total number of nominations created
(define-read-only (get-total-nominations)
  (- (var-get next-nomination-id) u1)
)
