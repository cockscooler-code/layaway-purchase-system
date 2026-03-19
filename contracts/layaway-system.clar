;; Layaway Purchase System Smart Contract
;; Enables gradual payment for items with funds locked until full payment

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-not-authorized (err u100))
(define-constant err-plan-not-found (err u101))
(define-constant err-purchase-not-found (err u102))
(define-constant err-invalid-amount (err u103))
(define-constant err-plan-already-active (err u104))
(define-constant err-insufficient-deposit (err u105))
(define-constant err-payment-too-large (err u106))
(define-constant err-already-completed (err u107))
(define-constant err-not-defaulted (err u108))
(define-constant err-deadline-not-passed (err u109))
(define-constant err-plan-cancelled (err u110))
(define-constant err-purchase-active (err u111))
(define-constant err-invalid-installments (err u112))
(define-constant err-invalid-duration (err u113))

;; Data Variables
(define-data-var plan-counter uint u0)
(define-data-var purchase-counter uint u0)

;; Plan statuses: 1=active, 2=in-progress, 3=completed, 4=cancelled, 5=defaulted
;; Purchase statuses: 1=active, 2=completed, 3=cancelled, 4=defaulted

;; Data Maps
(define-map layaway-plans
  { plan-id: uint }
  {
    seller: principal,
    item-name: (string-ascii 100),
    item-description: (string-ascii 500),
    total-price: uint,
    deposit-amount: uint,
    installment-amount: uint,
    number-of-installments: uint,
    duration-blocks: uint,
    status: uint,
    created-at: uint
  }
)

(define-map layaway-purchases
  { purchase-id: uint }
  {
    plan-id: uint,
    buyer: principal,
    amount-paid: uint,
    payments-made: uint,
    started-at: uint,
    deadline-block: uint,
    status: uint,
    last-payment-block: uint
  }
)

(define-map payment-records
  { purchase-id: uint, payment-number: uint }
  {
    amount: uint,
    block-height: uint,
    timestamp: uint
  }
)

(define-map buyer-purchases
  { buyer: principal, plan-id: uint }
  { purchase-id: uint }
)

(define-map seller-plan-count
  { seller: principal }
  { count: uint }
)

;; Private Functions
(define-private (calculate-remaining-amount (total uint) (paid uint))
  (if (>= paid total)
    u0
    (- total paid)
  )
)

(define-private (is-payment-overdue (deadline uint))
  (> stacks-block-height deadline)
)

(define-private (calculate-cancellation-fee (amount-paid uint))
  (/ (* amount-paid u10) u100)
)

(define-private (increment-plan-counter)
  (let ((current (var-get plan-counter)))
    (var-set plan-counter (+ current u1))
    current
  )
)

(define-private (increment-purchase-counter)
  (let ((current (var-get purchase-counter)))
    (var-set purchase-counter (+ current u1))
    current
  )
)

;; Read-Only Functions
(define-read-only (get-plan-details (plan-id uint))
  (map-get? layaway-plans { plan-id: plan-id })
)

(define-read-only (get-purchase-details (purchase-id uint))
  (map-get? layaway-purchases { purchase-id: purchase-id })
)

(define-read-only (get-payment-record (purchase-id uint) (payment-number uint))
  (map-get? payment-records { purchase-id: purchase-id, payment-number: payment-number })
)

(define-read-only (get-buyer-purchase (buyer principal) (plan-id uint))
  (map-get? buyer-purchases { buyer: buyer, plan-id: plan-id })
)

(define-read-only (get-seller-plan-count (seller principal))
  (default-to { count: u0 } (map-get? seller-plan-count { seller: seller }))
)

(define-read-only (calculate-refund-amount (purchase-id uint))
  (match (map-get? layaway-purchases { purchase-id: purchase-id })
    purchase
    (let
      (
        (amount-paid (get amount-paid purchase))
        (cancellation-fee (calculate-cancellation-fee amount-paid))
      )
      (ok (- amount-paid cancellation-fee))
    )
    (err err-purchase-not-found)
  )
)

(define-read-only (get-remaining-balance (purchase-id uint))
  (match (map-get? layaway-purchases { purchase-id: purchase-id })
    purchase
    (match (map-get? layaway-plans { plan-id: (get plan-id purchase) })
      plan
      (ok (calculate-remaining-amount (get total-price plan) (get amount-paid purchase)))
      (err err-plan-not-found)
    )
    (err err-purchase-not-found)
  )
)

(define-read-only (is-purchase-defaulted (purchase-id uint))
  (match (map-get? layaway-purchases { purchase-id: purchase-id })
    purchase
    (ok (and
      (is-eq (get status purchase) u1)
      (is-payment-overdue (get deadline-block purchase))
    ))
    (err err-purchase-not-found)
  )
)

(define-read-only (get-plan-counter)
  (ok (var-get plan-counter))
)

(define-read-only (get-purchase-counter)
  (ok (var-get purchase-counter))
)

;; Public Functions
(define-public (create-layaway-plan
  (item-name (string-ascii 100))
  (item-description (string-ascii 500))
  (total-price uint)
  (deposit-amount uint)
  (number-of-installments uint)
  (duration-blocks uint)
)
  (let
    (
      (plan-id (increment-plan-counter))
      (installment-amount (/ (- total-price deposit-amount) number-of-installments))
    )
    (asserts! (> total-price u0) err-invalid-amount)
    (asserts! (> deposit-amount u0) err-invalid-amount)
    (asserts! (>= total-price deposit-amount) err-invalid-amount)
    (asserts! (> number-of-installments u0) err-invalid-installments)
    (asserts! (> duration-blocks u0) err-invalid-duration)
    
    (map-set layaway-plans
      { plan-id: plan-id }
      {
        seller: tx-sender,
        item-name: item-name,
        item-description: item-description,
        total-price: total-price,
        deposit-amount: deposit-amount,
        installment-amount: installment-amount,
        number-of-installments: number-of-installments,
        duration-blocks: duration-blocks,
        status: u1,
        created-at: stacks-block-height
      }
    )
    
    (match (map-get? seller-plan-count { seller: tx-sender })
      existing
      (map-set seller-plan-count
        { seller: tx-sender }
        { count: (+ (get count existing) u1) }
      )
      (map-set seller-plan-count
        { seller: tx-sender }
        { count: u1 }
      )
    )
    
    (ok plan-id)
  )
)

(define-public (start-layaway-purchase (plan-id uint))
  (let
    (
      (plan (unwrap! (map-get? layaway-plans { plan-id: plan-id }) err-plan-not-found))
      (deposit (get deposit-amount plan))
      (purchase-id (increment-purchase-counter))
      (deadline (+ stacks-block-height (get duration-blocks plan)))
    )
    (asserts! (is-eq (get status plan) u1) err-plan-already-active)
    (asserts! (is-none (map-get? buyer-purchases { buyer: tx-sender, plan-id: plan-id })) err-purchase-active)
    
    (try! (stx-transfer? deposit tx-sender (as-contract tx-sender)))
    
    (map-set layaway-purchases
      { purchase-id: purchase-id }
      {
        plan-id: plan-id,
        buyer: tx-sender,
        amount-paid: deposit,
        payments-made: u1,
        started-at: stacks-block-height,
        deadline-block: deadline,
        status: u1,
        last-payment-block: stacks-block-height
      }
    )
    
    (map-set payment-records
      { purchase-id: purchase-id, payment-number: u1 }
      {
        amount: deposit,
        block-height: stacks-block-height,
        timestamp: stacks-block-height
      }
    )
    
    (map-set buyer-purchases
      { buyer: tx-sender, plan-id: plan-id }
      { purchase-id: purchase-id }
    )
    
    (map-set layaway-plans
      { plan-id: plan-id }
      (merge plan { status: u2 })
    )
    
    (ok purchase-id)
  )
)

(define-public (make-payment (purchase-id uint) (amount uint))
  (let
    (
      (purchase (unwrap! (map-get? layaway-purchases { purchase-id: purchase-id }) err-purchase-not-found))
      (plan (unwrap! (map-get? layaway-plans { plan-id: (get plan-id purchase) }) err-plan-not-found))
      (remaining (calculate-remaining-amount (get total-price plan) (get amount-paid purchase)))
      (new-amount-paid (+ (get amount-paid purchase) amount))
      (new-payments-made (+ (get payments-made purchase) u1))
    )
    (asserts! (is-eq (get buyer purchase) tx-sender) err-not-authorized)
    (asserts! (is-eq (get status purchase) u1) err-already-completed)
    (asserts! (> amount u0) err-invalid-amount)
    (asserts! (<= amount remaining) err-payment-too-large)
    (asserts! (not (is-payment-overdue (get deadline-block purchase))) err-deadline-not-passed)
    
    (try! (stx-transfer? amount tx-sender (as-contract tx-sender)))
    
    (map-set layaway-purchases
      { purchase-id: purchase-id }
      (merge purchase {
        amount-paid: new-amount-paid,
        payments-made: new-payments-made,
        last-payment-block: stacks-block-height
      })
    )
    
    (map-set payment-records
      { purchase-id: purchase-id, payment-number: new-payments-made }
      {
        amount: amount,
        block-height: stacks-block-height,
        timestamp: stacks-block-height
      }
    )
    
    (ok new-amount-paid)
  )
)

(define-public (complete-purchase (purchase-id uint))
  (let
    (
      (purchase (unwrap! (map-get? layaway-purchases { purchase-id: purchase-id }) err-purchase-not-found))
      (plan (unwrap! (map-get? layaway-plans { plan-id: (get plan-id purchase) }) err-plan-not-found))
    )
    (asserts! (is-eq (get buyer purchase) tx-sender) err-not-authorized)
    (asserts! (is-eq (get status purchase) u1) err-already-completed)
    (asserts! (>= (get amount-paid purchase) (get total-price plan)) err-invalid-amount)
    
    (map-set layaway-purchases
      { purchase-id: purchase-id }
      (merge purchase { status: u2 })
    )
    
    (ok true)
  )
)

(define-public (finalize-completed-plan (purchase-id uint))
  (let
    (
      (purchase (unwrap! (map-get? layaway-purchases { purchase-id: purchase-id }) err-purchase-not-found))
      (plan (unwrap! (map-get? layaway-plans { plan-id: (get plan-id purchase) }) err-plan-not-found))
      (total-paid (get amount-paid purchase))
    )
    (asserts! (is-eq (get seller plan) tx-sender) err-not-authorized)
    (asserts! (is-eq (get status purchase) u2) err-not-defaulted)
    
    (try! (as-contract (stx-transfer? total-paid tx-sender (get seller plan))))
    
    (map-set layaway-plans
      { plan-id: (get plan-id purchase) }
      (merge plan { status: u3 })
    )
    
    (ok total-paid)
  )
)

(define-public (cancel-purchase (purchase-id uint))
  (let
    (
      (purchase (unwrap! (map-get? layaway-purchases { purchase-id: purchase-id }) err-purchase-not-found))
      (plan (unwrap! (map-get? layaway-plans { plan-id: (get plan-id purchase) }) err-plan-not-found))
      (amount-paid (get amount-paid purchase))
      (cancellation-fee (calculate-cancellation-fee amount-paid))
      (refund-amount (- amount-paid cancellation-fee))
    )
    (asserts! (is-eq (get buyer purchase) tx-sender) err-not-authorized)
    (asserts! (is-eq (get status purchase) u1) err-already-completed)
    
    (if (> refund-amount u0)
      (try! (as-contract (stx-transfer? refund-amount tx-sender (get buyer purchase))))
      true
    )
    
    (if (> cancellation-fee u0)
      (try! (as-contract (stx-transfer? cancellation-fee tx-sender (get seller plan))))
      true
    )
    
    (map-set layaway-purchases
      { purchase-id: purchase-id }
      (merge purchase { status: u3 })
    )
    
    (map-set layaway-plans
      { plan-id: (get plan-id purchase) }
      (merge plan { status: u1 })
    )
    
    (ok refund-amount)
  )
)

(define-public (claim-defaulted-plan (purchase-id uint))
  (let
    (
      (purchase (unwrap! (map-get? layaway-purchases { purchase-id: purchase-id }) err-purchase-not-found))
      (plan (unwrap! (map-get? layaway-plans { plan-id: (get plan-id purchase) }) err-plan-not-found))
      (amount-paid (get amount-paid purchase))
    )
    (asserts! (is-eq (get seller plan) tx-sender) err-not-authorized)
    (asserts! (is-eq (get status purchase) u1) err-not-defaulted)
    (asserts! (is-payment-overdue (get deadline-block purchase)) err-deadline-not-passed)
    
    (try! (as-contract (stx-transfer? amount-paid tx-sender (get seller plan))))
    
    (map-set layaway-purchases
      { purchase-id: purchase-id }
      (merge purchase { status: u4 })
    )
    
    (map-set layaway-plans
      { plan-id: (get plan-id purchase) }
      (merge plan { status: u5 })
    )
    
    (ok amount-paid)
  )
)

(define-public (cancel-plan-by-seller (plan-id uint))
  (let
    (
      (plan (unwrap! (map-get? layaway-plans { plan-id: plan-id }) err-plan-not-found))
    )
    (asserts! (is-eq (get seller plan) tx-sender) err-not-authorized)
    (asserts! (is-eq (get status plan) u1) err-purchase-active)
    
    (map-set layaway-plans
      { plan-id: plan-id }
      (merge plan { status: u4 })
    )
    
    (ok true)
  )
)

;; title: layaway-system
;; version:
;; summary:
;; description:

;; traits
;;

;; token definitions
;;

;; constants
;;

;; data vars
;;

;; data maps
;;

;; public functions
;;

;; read only functions
;;

;; private functions
;;

