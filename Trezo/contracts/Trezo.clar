;; Trezo Smart Contract
;; A decentralized treasury system for community-driven quest funding

;; Constants
(define-constant treasury-master tx-sender)
(define-constant err-master-only (err u100))
(define-constant err-quest-unavailable (err u101))
(define-constant err-forbidden (err u102))
(define-constant err-invalid-input (err u103))
(define-constant err-quest-sealed (err u104))
(define-constant err-milestone-unmet (err u105))
(define-constant err-repeat-donation (err u106))
(define-constant err-treasury-depleted (err u107))
(define-constant err-cutoff-reached (err u108))
(define-constant err-cutoff-pending (err u109))
(define-constant err-bad-cutoff (err u110))

;; Data Variables
(define-data-var quest-sequence uint u1)
(define-data-var treasury-cut uint u250) ;; 2.5% treasury cut (250 basis points)

;; Data Maps
(define-map quests
  uint
  {
    initiator: principal,
    quest-label: (string-ascii 100),
    quest-summary: (string-ascii 500),
    milestone-value: uint,
    accumulated-value: uint,
    cutoff-height: uint,
    live-status: bool,
    completed-status: bool,
    payee: principal
  }
)

(define-map donations
  {quest-id: uint, donor: principal}
  {donation-size: uint, donation-block: uint}
)

(define-map donor-totals
  {quest-id: uint, donor: principal}
  uint
)

(define-map quest-donors
  uint
  (list 100 principal)
)

;; Read-only functions
(define-read-only (fetch-quest (quest-id uint))
  (map-get? quests quest-id)
)

(define-read-only (fetch-donation (quest-id uint) (donor principal))
  (map-get? donations {quest-id: quest-id, donor: donor})
)

(define-read-only (fetch-donor-total (quest-id uint) (donor principal))
  (default-to u0 (map-get? donor-totals {quest-id: quest-id, donor: donor}))
)

(define-read-only (fetch-quest-donors (quest-id uint))
  (default-to (list) (map-get? quest-donors quest-id))
)

(define-read-only (fetch-quest-sequence)
  (var-get quest-sequence)
)

(define-read-only (fetch-treasury-cut)
  (var-get treasury-cut)
)

(define-read-only (verify-quest-expired (quest-id uint))
  (match (fetch-quest quest-id)
    quest-record (> stacks-block-height (get cutoff-height quest-record))
    true
  )
)

(define-read-only (compute-treasury-cut (amount uint))
  (/ (* amount (var-get treasury-cut)) u10000)
)

;; Private functions
(define-private (enlist-donor (quest-id uint) (donor principal))
  (let (
    (enrolled-donors (fetch-quest-donors quest-id))
  )
    (if (is-none (index-of enrolled-donors donor))
      (begin
        (map-set quest-donors quest-id (unwrap! (as-max-len? (append enrolled-donors donor) u100) (err u999)))
        (ok true)
      )
      (ok true)
    )
  )
)

;; Public functions
(define-public (initiate-quest (quest-label (string-ascii 100)) (quest-summary (string-ascii 500)) (milestone-value uint) (cutoff-height uint) (payee principal))
  (let (
    (quest-id (var-get quest-sequence))
  )
    (asserts! (> milestone-value u0) err-invalid-input)
    (asserts! (> cutoff-height stacks-block-height) err-bad-cutoff)
    
    (map-set quests quest-id {
      initiator: tx-sender,
      quest-label: quest-label,
      quest-summary: quest-summary,
      milestone-value: milestone-value,
      accumulated-value: u0,
      cutoff-height: cutoff-height,
      live-status: true,
      completed-status: false,
      payee: payee
    })
    
    (var-set quest-sequence (+ quest-id u1))
    (ok quest-id)
  )
)

(define-public (donate-to-quest (quest-id uint) (amount uint))
  (let (
    (quest-record (unwrap! (fetch-quest quest-id) err-quest-unavailable))
    (prior-donation (fetch-donor-total quest-id tx-sender))
  )
    (asserts! (> amount u0) err-invalid-input)
    (asserts! (get live-status quest-record) err-quest-sealed)
    (asserts! (not (verify-quest-expired quest-id)) err-cutoff-reached)
    
    (try! (stx-transfer? amount tx-sender (as-contract tx-sender)))
    
    (map-set donations {quest-id: quest-id, donor: tx-sender} {
      donation-size: amount,
      donation-block: stacks-block-height
    })
    
    (map-set donor-totals {quest-id: quest-id, donor: tx-sender} (+ prior-donation amount))
    
    (try! (enlist-donor quest-id tx-sender))
    
    (map-set quests quest-id (merge quest-record {
      accumulated-value: (+ (get accumulated-value quest-record) amount)
    }))
    
    (ok true)
  )
)

(define-public (complete-quest (quest-id uint))
  (let (
    (quest-record (unwrap! (fetch-quest quest-id) err-quest-unavailable))
    (cut-portion (compute-treasury-cut (get accumulated-value quest-record)))
    (payee-portion (- (get accumulated-value quest-record) cut-portion))
  )
    (asserts! (or (is-eq tx-sender (get initiator quest-record)) (is-eq tx-sender treasury-master)) err-forbidden)
    (asserts! (get live-status quest-record) err-quest-sealed)
    (asserts! (>= (get accumulated-value quest-record) (get milestone-value quest-record)) err-milestone-unmet)
    
    (try! (as-contract (stx-transfer? payee-portion tx-sender (get payee quest-record))))
    (try! (as-contract (stx-transfer? cut-portion tx-sender treasury-master)))
    
    (map-set quests quest-id (merge quest-record {
      live-status: false,
      completed-status: true
    }))
    
    (ok true)
  )
)

(define-public (terminate-quest (quest-id uint))
  (let (
    (quest-record (unwrap! (fetch-quest quest-id) err-quest-unavailable))
  )
    (asserts! (or (is-eq tx-sender (get initiator quest-record)) (is-eq tx-sender treasury-master)) err-forbidden)
    (asserts! (get live-status quest-record) err-quest-sealed)
    (asserts! (not (get completed-status quest-record)) err-quest-sealed)
    
    (map-set quests quest-id (merge quest-record {
      live-status: false
    }))
    
    (ok true)
  )
)

(define-public (distribute-refunds (quest-id uint))
  (let (
    (quest-record (unwrap! (fetch-quest quest-id) err-quest-unavailable))
    (donors (fetch-quest-donors quest-id))
  )
    (asserts! (or (is-eq tx-sender (get initiator quest-record)) (is-eq tx-sender treasury-master)) err-forbidden)
    (asserts! (not (get live-status quest-record)) err-quest-sealed)
    (asserts! (not (get completed-status quest-record)) err-quest-sealed)
    (asserts! (or (verify-quest-expired quest-id) (< (get accumulated-value quest-record) (get milestone-value quest-record))) err-cutoff-pending)
    
    (fold reimburse-donor donors (ok true))
  )
)

(define-private (reimburse-donor (donor principal) (previous-outcome (response bool uint)))
  (match previous-outcome
    success-case (let (
      (quest-id (var-get quest-sequence))
      (refund-sum (fetch-donor-total quest-id donor))
    )
      (if (> refund-sum u0)
        (begin
          (try! (as-contract (stx-transfer? refund-sum tx-sender donor)))
          (map-delete donor-totals {quest-id: quest-id, donor: donor})
          (ok true)
        )
        (ok true)
      )
    )
    error-case (err error-case)
  )
)

(define-public (retrieve-donation (quest-id uint))
  (let (
    (quest-record (unwrap! (fetch-quest quest-id) err-quest-unavailable))
    (refund-sum (fetch-donor-total quest-id tx-sender))
  )
    (asserts! (> refund-sum u0) err-quest-unavailable)
    (asserts! (not (get live-status quest-record)) err-quest-sealed)
    (asserts! (not (get completed-status quest-record)) err-quest-sealed)
    
    (try! (as-contract (stx-transfer? refund-sum tx-sender tx-sender)))
    
    (map-delete donor-totals {quest-id: quest-id, donor: tx-sender})
    
    (ok true)
  )
)

;; Admin functions
(define-public (modify-treasury-cut (new-cut uint))
  (begin
    (asserts! (is-eq tx-sender treasury-master) err-master-only)
    (asserts! (<= new-cut u1000) err-invalid-input)
    (var-set treasury-cut new-cut)
    (ok true)
  )
)

(define-public (emergency-seal-quest (quest-id uint))
  (let (
    (quest-record (unwrap! (fetch-quest quest-id) err-quest-unavailable))
  )
    (asserts! (is-eq tx-sender treasury-master) err-master-only)
    
    (map-set quests quest-id (merge quest-record {
      live-status: false
    }))
    
    (ok true)
  )
)